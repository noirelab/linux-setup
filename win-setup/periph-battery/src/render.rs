//! Renderizacao do widget: GDI+ em bitmap PARGB + UpdateLayeredWindow (fundo transparente).
//! Medidas espelham a taskbar do Windows 11: texto 12 px, icones 16 px (a 96 DPI).

use crate::hid::Battery;
use std::ffi::c_void;
use std::ptr::null_mut;
use windows::Win32::Foundation::*;
use windows::Win32::Graphics::Gdi::*;
use windows::Win32::Graphics::GdiPlus::*;
use windows::Win32::UI::WindowsAndMessaging::*;
use windows::core::{PCWSTR, w};

const PIXEL_FORMAT_32BPP_PARGB: i32 = 0x000E_200B;

struct Palette {
    fg: u32,
    dim: u32,
    warn: u32,
}

fn palette(light: bool) -> Palette {
    if light {
        Palette {
            fg: 0xFF1A1A1A,
            dim: 0x991A1A1A,
            warn: 0xFFC42B1C,
        }
    } else {
        Palette {
            fg: 0xFFFFFFFF,
            dim: 0x99FFFFFF,
            warn: 0xFFFF7B72,
        }
    }
}

/// Onde e com que escala desenhar: DPI do monitor, tema da taskbar e a borda direita (`right`),
/// o topo (`top`) e a altura (`h`) da taskbar, em pixels de tela.
#[derive(Clone, Copy)]
pub struct Placement {
    pub dpi: u32,
    pub light: bool,
    pub right: i32,
    pub top: i32,
    pub h: i32,
}

pub struct Renderer {
    token: usize,
    fmt: *mut GpStringFormat,
    family: *mut GpFontFamily,
}

impl Renderer {
    pub fn new() -> Self {
        unsafe {
            let input = GdiplusStartupInput {
                GdiplusVersion: 1,
                ..Default::default()
            };
            let mut token = 0usize;
            GdiplusStartup(&mut token, &input, null_mut());

            let mut fmt = null_mut();
            GdipStringFormatGetGenericTypographic(&mut fmt);
            GdipSetStringFormatLineAlign(fmt, StringAlignmentCenter);
            GdipSetStringFormatAlign(fmt, StringAlignmentNear);

            // Fonte da taskbar do Windows 11, com fallback para a Segoe UI.
            let mut family = null_mut();
            let st =
                GdipCreateFontFamilyFromName(w!("Segoe UI Variable Text"), null_mut(), &mut family);
            if st.0 != 0 || family.is_null() {
                GdipCreateFontFamilyFromName(w!("Segoe UI"), null_mut(), &mut family);
            }
            Self { token, fmt, family }
        }
    }

    /// Desenha o widget e o publica na janela.
    pub fn present(
        &self,
        hwnd: HWND,
        place: Placement,
        mouse: Option<Battery>,
        kbd: Option<Battery>,
    ) {
        let Placement {
            dpi,
            light,
            right,
            top,
            h,
        } = place;
        unsafe {
            let s = dpi as f32 / 96.0;
            let pal = palette(light);
            let max_w = (320.0 * s) as i32;

            // DIB 32 bpp + bitmap GDI+ PARGB sobre a mesma memoria.
            let bi = BITMAPINFO {
                bmiHeader: BITMAPINFOHEADER {
                    biSize: size_of::<BITMAPINFOHEADER>() as u32,
                    biWidth: max_w,
                    biHeight: -h,
                    biPlanes: 1,
                    biBitCount: 32,
                    biCompression: BI_RGB.0,
                    ..Default::default()
                },
                ..Default::default()
            };
            let mut bits: *mut c_void = null_mut();
            let Result::Ok(dib) = CreateDIBSection(None, &bi, DIB_RGB_COLORS, &mut bits, None, 0)
            else {
                return;
            };
            let memdc = CreateCompatibleDC(None);
            let old = SelectObject(memdc, dib.into());

            let mut bmp: *mut GpBitmap = null_mut();
            GdipCreateBitmapFromScan0(
                max_w,
                h,
                max_w * 4,
                PIXEL_FORMAT_32BPP_PARGB,
                Some(bits as *const u8),
                &mut bmp,
            );
            let mut g: *mut GpGraphics = null_mut();
            GdipGetImageGraphicsContext(bmp as *mut GpImage, &mut g);
            GdipSetSmoothingMode(g, SmoothingModeAntiAlias);
            GdipSetPixelOffsetMode(g, PixelOffsetModeHighQuality);
            GdipSetTextRenderingHint(g, TextRenderingHintAntiAliasGridFit);
            // alfa 1: invisivel, mas a janela inteira recebe o clique direito
            GdipGraphicsClear(g, 0x0100_0000);

            let mut font: *mut GpFont = null_mut();
            GdipCreateFont(self.family, 12.0 * s, 0, UnitPixel, &mut font);

            let icon = 16.0 * s;
            let gap_icon = 6.0 * s;
            let gap_item = 14.0 * s;
            let pad = 6.0 * s;
            let hf = h as f32;

            let items = [(Kind::Mouse, mouse), (Kind::Keyboard, kbd)];
            let mut x = pad;
            for (i, (kind, bat)) in items.iter().enumerate() {
                if i > 0 {
                    x += gap_item;
                }
                let color = match bat {
                    None => pal.dim,
                    Some(b) if b.percent <= 20 && !b.charging => pal.warn,
                    _ => pal.fg,
                };
                draw_icon(g, *kind, x, (hf - icon) / 2.0, icon / 24.0, color);
                x += icon + gap_icon;

                let text = match bat {
                    Some(b) => format!("{}%", b.percent),
                    None => "--".to_string(),
                };
                let wide: Vec<u16> = text.encode_utf16().collect();
                let mut rc = RectF {
                    X: x,
                    Y: 0.0,
                    Width: 200.0 * s,
                    Height: hf,
                };
                let mut bounds = RectF::default();
                GdipMeasureString(
                    g,
                    PCWSTR(wide.as_ptr()),
                    wide.len() as i32,
                    font,
                    &rc,
                    self.fmt,
                    &mut bounds,
                    null_mut(),
                    null_mut(),
                );
                // Texto como contorno: preenchimento + traco fino, para o peso ficar proximo
                // do texto ClearType da taskbar (o GDI+ com alfa so faz antialias em cinza).
                rc.Width = bounds.Width + 2.0;
                let mut path: *mut GpPath = null_mut();
                GdipCreatePath(FillModeAlternate, &mut path);
                GdipAddPathString(
                    path,
                    PCWSTR(wide.as_ptr()),
                    wide.len() as i32,
                    self.family,
                    0,
                    12.0 * s,
                    &rc,
                    self.fmt,
                );
                let mut brush: *mut GpSolidFill = null_mut();
                GdipCreateSolidFill(color, &mut brush);
                GdipFillPath(g, brush as *mut GpBrush, path);
                GdipDeleteBrush(brush as *mut GpBrush);
                GdipDeletePath(path);
                x += bounds.Width;

                if matches!(bat, Some(b) if b.charging) {
                    x += 2.0 * s;
                    let bh = 12.0 * s;
                    draw_bolt(g, x, (hf - bh) / 2.0, bh / 24.0, color);
                    x += 9.0 * s;
                }
            }
            let width = ((x + pad).ceil() as i32).min(max_w);

            // Antialias do GDI+ e linear; a taskbar renderiza texto claro sobre escuro com
            // correcao de gama (DirectWrite), que deixa o traco mais cheio. Reforca o alfa.
            GdipFlush(g, FlushIntentionSync);
            let lut = gamma_lut(0.3);
            let px = std::slice::from_raw_parts_mut(bits as *mut u32, (max_w * h) as usize);
            for p in px.iter_mut() {
                let a = *p >> 24;
                if a > 1 && a < 255 {
                    let na = lut[a as usize] as u32;
                    let scale = |c: u32| ((c * na + a / 2) / a).min(255);
                    *p = (na << 24)
                        | (scale((*p >> 16) & 0xFF) << 16)
                        | (scale((*p >> 8) & 0xFF) << 8)
                        | scale(*p & 0xFF);
                }
            }

            let dst = POINT {
                x: right - width,
                y: top,
            };
            let size = SIZE { cx: width, cy: h };
            let src = POINT { x: 0, y: 0 };
            let blend = BLENDFUNCTION {
                BlendOp: AC_SRC_OVER as u8,
                BlendFlags: 0,
                SourceConstantAlpha: 255,
                AlphaFormat: AC_SRC_ALPHA as u8,
            };
            let _ = UpdateLayeredWindow(
                hwnd,
                None,
                Some(&dst),
                Some(&size),
                Some(memdc),
                Some(&src),
                COLORREF(0),
                Some(&blend),
                ULW_ALPHA,
            );

            GdipDeleteFont(font);
            GdipDeleteGraphics(g);
            GdipDisposeImage(bmp as *mut GpImage);
            SelectObject(memdc, old);
            let _ = DeleteDC(memdc);
            let _ = DeleteObject(dib.into());
        }
    }
}

impl Drop for Renderer {
    fn drop(&mut self) {
        unsafe {
            GdipDeleteStringFormat(self.fmt);
            GdipDeleteFontFamily(self.family);
            GdiplusShutdown(self.token);
        }
    }
}

fn gamma_lut(exp: f32) -> [u8; 256] {
    let mut t = [0u8; 256];
    for (i, v) in t.iter_mut().enumerate() {
        *v = (255.0 * (i as f32 / 255.0).powf(exp)).round() as u8;
    }
    t
}

#[derive(Clone, Copy)]
enum Kind {
    Mouse,
    Keyboard,
}

/// Icones Lucide (grade 24x24, traco 2, pontas redondas), escalados por `k`.
unsafe fn draw_icon(g: *mut GpGraphics, kind: Kind, ox: f32, oy: f32, k: f32, color: u32) {
    unsafe {
        let mut pen: *mut GpPen = null_mut();
        // traco um pouco mais fino que 2/24 para casar com os icones da bandeja
        GdipCreatePen1(color, 1.5 * k, UnitPixel, &mut pen);
        GdipSetPenLineCap197819(pen, LineCapRound, LineCapRound, DashCapRound);
        GdipSetPenLineJoin(pen, LineJoinRound);

        let px = |v: f32| v * k;
        match kind {
            Kind::Mouse => {
                // rect x=5 y=2 w=14 h=20 rx=7
                let mut path: *mut GpPath = null_mut();
                GdipCreatePath(FillModeAlternate, &mut path);
                GdipAddPathArc(
                    path,
                    ox + px(5.0),
                    oy + px(2.0),
                    px(14.0),
                    px(14.0),
                    180.0,
                    180.0,
                );
                GdipAddPathArc(
                    path,
                    ox + px(5.0),
                    oy + px(8.0),
                    px(14.0),
                    px(14.0),
                    0.0,
                    180.0,
                );
                GdipClosePathFigure(path);
                GdipDrawPath(g, pen, path);
                GdipDeletePath(path);
                GdipDrawLine(
                    g,
                    pen,
                    ox + px(12.0),
                    oy + px(6.0),
                    ox + px(12.0),
                    oy + px(10.0),
                );
            }
            Kind::Keyboard => {
                // rect x=2 y=4 w=20 h=16 rx=2
                let mut path: *mut GpPath = null_mut();
                GdipCreatePath(FillModeAlternate, &mut path);
                let (l, t, r, b, d) = (2.0, 4.0, 22.0, 20.0, 4.0);
                GdipAddPathArc(path, ox + px(l), oy + px(t), px(d), px(d), 180.0, 90.0);
                GdipAddPathArc(path, ox + px(r - d), oy + px(t), px(d), px(d), 270.0, 90.0);
                GdipAddPathArc(
                    path,
                    ox + px(r - d),
                    oy + px(b - d),
                    px(d),
                    px(d),
                    0.0,
                    90.0,
                );
                GdipAddPathArc(path, ox + px(l), oy + px(b - d), px(d), px(d), 90.0, 90.0);
                GdipClosePathFigure(path);
                GdipDrawPath(g, pen, path);
                GdipDeletePath(path);
                for (dx, dy) in [
                    (6.0, 8.0),
                    (10.0, 8.0),
                    (14.0, 8.0),
                    (18.0, 8.0),
                    (8.0, 12.0),
                    (12.0, 12.0),
                    (16.0, 12.0),
                ] {
                    GdipDrawLine(
                        g,
                        pen,
                        ox + px(dx),
                        oy + px(dy),
                        ox + px(dx + 0.01),
                        oy + px(dy),
                    );
                }
                GdipDrawLine(
                    g,
                    pen,
                    ox + px(7.0),
                    oy + px(16.0),
                    ox + px(17.0),
                    oy + px(16.0),
                );
            }
        }
        GdipDeletePen(pen);
    }
}

/// Raio (Lucide "zap") simplificado, preenchido.
unsafe fn draw_bolt(g: *mut GpGraphics, ox: f32, oy: f32, k: f32, color: u32) {
    unsafe {
        let pts = [
            (13.0, 2.0),
            (3.0, 14.0),
            (12.0, 14.0),
            (11.0, 22.0),
            (21.0, 10.0),
            (12.0, 10.0),
        ];
        let mut path: *mut GpPath = null_mut();
        GdipCreatePath(FillModeAlternate, &mut path);
        for i in 0..pts.len() {
            let (x1, y1) = pts[i];
            let (x2, y2) = pts[(i + 1) % pts.len()];
            GdipAddPathLine(path, ox + x1 * k, oy + y1 * k, ox + x2 * k, oy + y2 * k);
        }
        GdipClosePathFigure(path);
        let mut brush: *mut GpSolidFill = null_mut();
        GdipCreateSolidFill(color, &mut brush);
        GdipFillPath(g, brush as *mut GpBrush, path);
        GdipDeleteBrush(brush as *mut GpBrush);
        GdipDeletePath(path);
    }
}
