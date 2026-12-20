//! Leitura de bateria do MX Master 4 (Logi Bolt, HID++ 2.0) e do Aula F99 Pro (dongle 2.4G).

use hidapi::{HidApi, HidDevice};
use std::sync::atomic::{AtomicU8, Ordering};
use std::time::{Duration, Instant};

const SW_ID: u8 = 0x07;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Battery {
    pub percent: u8,
    pub charging: bool,
}

// Slot do mouse no receiver Bolt. 0 = ainda desconhecido.
static MOUSE_SLOT: AtomicU8 = AtomicU8::new(0);

fn open(api: &HidApi, vid: u16, pid: u16, page: u16, usage: u16) -> Option<HidDevice> {
    api.device_list()
        .find(|d| {
            d.vendor_id() == vid
                && d.product_id() == pid
                && d.usage_page() == page
                && d.usage() == usage
        })?
        .open_device(api)
        .ok()
}

/// Envia um request HID++ 2.0 (report curto 0x10) e espera a resposta.
/// Dispositivo em repouso perde o primeiro pacote ao acordar, entao tenta 2 vezes.
fn request(
    short: &HidDevice,
    long: &HidDevice,
    idx: u8,
    feat: u8,
    func: u8,
    params: [u8; 3],
) -> Option<Vec<u8>> {
    request_once(short, long, idx, feat, func, params)
        .or_else(|| request_once(short, long, idx, feat, func, params))
}

fn request_once(
    short: &HidDevice,
    long: &HidDevice,
    idx: u8,
    feat: u8,
    func: u8,
    params: [u8; 3],
) -> Option<Vec<u8>> {
    let fs = (func << 4) | SW_ID;
    let msg = [0x10, idx, feat, fs, params[0], params[1], params[2]];
    short.write(&msg).ok()?;
    let end = Instant::now() + Duration::from_millis(300);
    let mut buf = [0u8; 64];
    while Instant::now() < end {
        for dev in [short, long] {
            // Erro de leitura (aparelho removido) volta na hora: desiste em vez de girar em loop.
            let Ok(n) = dev.read_timeout(&mut buf, 15) else {
                return None;
            };
            if n >= 7 && buf[1] == idx {
                if buf[2] == 0xFF || buf[2] == 0x8F {
                    return None;
                }
                if buf[2] == feat && buf[3] == fs {
                    return Some(buf[..n].to_vec());
                }
            }
        }
    }
    None
}

fn feature_index(short: &HidDevice, long: &HidDevice, idx: u8, id: u16) -> Option<u8> {
    let r = request(short, long, idx, 0x00, 0, [(id >> 8) as u8, id as u8, 0])?;
    (r[4] != 0).then_some(r[4])
}

fn unified_battery(short: &HidDevice, long: &HidDevice, idx: u8) -> Option<Battery> {
    let f = feature_index(short, long, idx, 0x1004)?;
    let r = request(short, long, idx, f, 1, [0; 3])?;
    // r[4] = % de carga, r[6] = status (0 descarregando, 1 e 2 carregando, 3 cheia)
    Some(Battery {
        percent: r[4].min(100),
        charging: matches!(r[6], 1 | 2),
    })
}

pub fn mouse(api: &HidApi) -> Option<Battery> {
    let (v, p) = (0x046D, 0xC548);
    let short = open(api, v, p, 0xFF00, 0x0001)?;
    let long = open(api, v, p, 0xFF00, 0x0002)?;

    // Mouse em repouso leva mais de 600 ms para acordar: repete a varredura ate 3 vezes.
    for _ in 0..3 {
        let cached = MOUSE_SLOT.load(Ordering::Relaxed);
        if cached != 0 {
            if let Some(b) = unified_battery(&short, &long, cached) {
                return Some(b);
            }
            MOUSE_SLOT.store(0, Ordering::Relaxed);
        }
        for idx in 1..=6u8 {
            if let Some(b) = unified_battery(&short, &long, idx) {
                MOUSE_SLOT.store(idx, Ordering::Relaxed);
                return Some(b);
            }
        }
        std::thread::sleep(Duration::from_millis(500));
    }
    None
}

/// Feature report 0x06 do dongle: [06 00 02 BAT BAT BAT ..]. O byte 3 foi lido como 100
/// com a bateria cheia; ainda nao validado com a carga abaixo disso.
pub fn keyboard(api: &HidApi) -> Option<Battery> {
    let dev = open(api, 0x3554, 0xFA09, 0xFF04, 0x0002)?;
    let mut b = [0u8; 8];
    b[0] = 0x06;
    let n = dev.get_feature_report(&mut b).ok()?;
    (n >= 4 && b[3] <= 100).then_some(Battery {
        percent: b[3],
        charging: false,
    })
}
