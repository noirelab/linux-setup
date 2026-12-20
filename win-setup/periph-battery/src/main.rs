#![windows_subsystem = "windows"]

mod hid;
mod render;

use hid::Battery;
use hidapi::HidApi;
use render::{Placement, Renderer};
use std::cell::RefCell;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, MutexGuard};
use windows::Win32::Foundation::*;
use windows::Win32::Graphics::Gdi::{
    GetMonitorInfoW, MONITOR_DEFAULTTONEAREST, MONITORINFO, MonitorFromWindow,
};
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::System::Registry::*;
use windows::Win32::System::Threading::CreateMutexW;
use windows::Win32::UI::HiDpi::*;
use windows::Win32::UI::WindowsAndMessaging::*;
use windows::core::{PCWSTR, w};

const TIMER_POLL: usize = 1;
const TIMER_FOLLOW: usize = 2;
const WM_REFRESHED: u32 = WM_APP + 1;
const ID_QUIT: usize = 1;

/// Leituras seguidas sem resposta toleradas antes de mostrar "--". Um mouse em repouso pode
/// falhar uma varredura inteira; sem isso, o ultimo valor bom sumiria por 1 minuto.
const MAX_MISSES: u8 = 3;

#[derive(Clone, Copy)]
struct Slot {
    value: Option<Battery>,
    misses: u8,
}

impl Slot {
    const EMPTY: Slot = Slot {
        value: None,
        misses: 0,
    };

    fn merge(&mut self, new: Option<Battery>) {
        match new {
            Some(_) => {
                *self = Slot {
                    value: new,
                    misses: 0,
                }
            }
            None => {
                self.misses = self.misses.saturating_add(1);
                if self.misses > MAX_MISSES {
                    self.value = None;
                }
            }
        }
    }
}

static STATE: Mutex<(Slot, Slot)> = Mutex::new((Slot::EMPTY, Slot::EMPTY));
static POLLING: AtomicBool = AtomicBool::new(false);

/// Lock que sobrevive a uma thread de leitura que entrou em panic.
fn state() -> MutexGuard<'static, (Slot, Slot)> {
    STATE.lock().unwrap_or_else(|e| e.into_inner())
}

thread_local! {
    static RENDERER: RefCell<Option<Renderer>> = const { RefCell::new(None) };
}

fn taskbar_is_light() -> bool {
    unsafe {
        let mut v: u32 = 0;
        let mut size = 4u32;
        let _ = RegGetValueW(
            HKEY_CURRENT_USER,
            w!("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
            w!("SystemUsesLightTheme"),
            RRF_RT_REG_DWORD,
            None,
            Some(&mut v as *mut u32 as *mut _),
            Some(&mut size),
        );
        v != 0
    }
}

fn spawn_poll(hwnd: HWND) {
    // Uma leitura por vez: o hidapi so admite uma instancia viva e o poll pode levar segundos.
    if POLLING.swap(true, Ordering::AcqRel) {
        return;
    }
    let raw = hwnd.0 as isize;
    std::thread::spawn(move || {
        let (m, k) = match HidApi::new() {
            Ok(api) => (hid::mouse(&api), hid::keyboard(&api)),
            Err(_) => (None, None),
        };
        {
            let mut st = state();
            st.0.merge(m);
            st.1.merge(k);
        }
        POLLING.store(false, Ordering::Release);
        unsafe {
            let _ = PostMessageW(Some(HWND(raw as _)), WM_REFRESHED, WPARAM(0), LPARAM(0));
        }
    });
}

/// True se a janela em primeiro plano cobre o monitor inteiro (jogo, video em tela cheia).
/// Nesse caso a taskbar some e o widget nao deve flutuar por cima.
fn foreground_is_fullscreen(own: HWND) -> bool {
    unsafe {
        let fg = GetForegroundWindow();
        if fg.0.is_null() || fg == own {
            return false;
        }
        let mut class = [0u16; 32];
        let n = GetClassNameW(fg, &mut class) as usize;
        let class = String::from_utf16_lossy(&class[..n]);
        if matches!(class.as_str(), "Progman" | "WorkerW" | "Shell_TrayWnd") {
            return false;
        }
        let mut wr = RECT::default();
        let mut mi = MONITORINFO {
            cbSize: size_of::<MONITORINFO>() as u32,
            ..Default::default()
        };
        let mon = MonitorFromWindow(fg, MONITOR_DEFAULTTONEAREST);
        if GetWindowRect(fg, &mut wr).is_err() || !GetMonitorInfoW(mon, &mut mi).as_bool() {
            return false;
        }
        let m = mi.rcMonitor;
        wr.left <= m.left && wr.top <= m.top && wr.right >= m.right && wr.bottom >= m.bottom
    }
}

/// Redesenha o widget encostado na esquerda da area de notificacao, na altura da taskbar.
fn update(hwnd: HWND) {
    unsafe {
        if foreground_is_fullscreen(hwnd) {
            if IsWindowVisible(hwnd).as_bool() {
                let _ = ShowWindow(hwnd, SW_HIDE);
            }
            return;
        }
        if !IsWindowVisible(hwnd).as_bool() {
            let _ = ShowWindow(hwnd, SW_SHOWNOACTIVATE);
        }
        // A taskbar volta para o topo quando recebe foco e cobre o widget: reafirma o TOPMOST.
        let _ = SetWindowPos(
            hwnd,
            Some(HWND_TOPMOST),
            0,
            0,
            0,
            0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE,
        );
        let Ok(tray) = FindWindowW(w!("Shell_TrayWnd"), PCWSTR::null()) else {
            return;
        };
        let mut tb = RECT::default();
        let _ = GetWindowRect(tray, &mut tb);
        let mut right = tb.right;
        if let Ok(notify) = FindWindowExW(Some(tray), None, w!("TrayNotifyWnd"), PCWSTR::null()) {
            let mut r = RECT::default();
            let _ = GetWindowRect(notify, &mut r);
            right = r.left;
        }
        // DPI do monitor da taskbar, nao do da janela (que nasce em 0,0 no monitor primario).
        let dpi = GetDpiForWindow(tray).max(96);
        let (m, k) = {
            let st = state();
            (st.0.value, st.1.value)
        };
        RENDERER.with(|r| {
            if let Some(r) = r.borrow().as_ref() {
                let place = Placement {
                    dpi,
                    light: taskbar_is_light(),
                    right,
                    top: tb.top,
                    h: tb.bottom - tb.top,
                };
                r.present(hwnd, place, m, k);
            }
        });
    }
}

unsafe extern "system" fn wndproc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
    unsafe {
        match msg {
            WM_TIMER => {
                match wp.0 {
                    TIMER_POLL => spawn_poll(hwnd),
                    TIMER_FOLLOW => update(hwnd),
                    _ => {}
                }
                LRESULT(0)
            }
            WM_REFRESHED => {
                update(hwnd);
                LRESULT(0)
            }
            WM_RBUTTONUP => {
                let Ok(menu) = CreatePopupMenu() else {
                    return LRESULT(0);
                };
                let _ = AppendMenuW(menu, MF_STRING, ID_QUIT, w!("Sair"));
                let mut pt = POINT::default();
                let _ = GetCursorPos(&mut pt);
                let _ = SetForegroundWindow(hwnd);
                let cmd = TrackPopupMenu(
                    menu,
                    TPM_RETURNCMD | TPM_RIGHTBUTTON,
                    pt.x,
                    pt.y,
                    None,
                    hwnd,
                    None,
                );
                let _ = DestroyMenu(menu);
                if cmd.0 as usize == ID_QUIT {
                    PostQuitMessage(0);
                }
                LRESULT(0)
            }
            WM_DESTROY => {
                PostQuitMessage(0);
                LRESULT(0)
            }
            _ => DefWindowProcW(hwnd, msg, wp, lp),
        }
    }
}

fn main() {
    unsafe {
        // Instancia unica: duas copias disputariam o mesmo receiver HID.
        let Ok(_single) = CreateMutexW(None, false, w!("Local\\periph-battery-widget")) else {
            return;
        };
        if GetLastError() == ERROR_ALREADY_EXISTS {
            return;
        }
        let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        RENDERER.with(|r| *r.borrow_mut() = Some(Renderer::new()));

        let hinst = GetModuleHandleW(None).unwrap();
        let class = w!("PeriphBatteryWidget");
        let wc = WNDCLASSW {
            lpfnWndProc: Some(wndproc),
            hInstance: hinst.into(),
            lpszClassName: class,
            hCursor: LoadCursorW(None, IDC_ARROW).unwrap(),
            ..Default::default()
        };
        RegisterClassW(&wc);
        let hwnd = CreateWindowExW(
            WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_TOPMOST | WS_EX_NOACTIVATE,
            class,
            w!("periph-battery"),
            WS_POPUP,
            0,
            0,
            1,
            1,
            None,
            None,
            Some(hinst.into()),
            None,
        )
        .unwrap();
        let _ = ShowWindow(hwnd, SW_SHOWNOACTIVATE);
        update(hwnd);
        spawn_poll(hwnd);
        SetTimer(Some(hwnd), TIMER_POLL, 60_000, None);
        SetTimer(Some(hwnd), TIMER_FOLLOW, 2_000, None);

        let mut msg = MSG::default();
        // GetMessageW devolve -1 em erro: so continua com > 0 (0 = WM_QUIT).
        while GetMessageW(&mut msg, None, 0, 0).0 > 0 {
            let _ = TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        RENDERER.with(|r| *r.borrow_mut() = None);
    }
}
