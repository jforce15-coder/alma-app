// Preparar el iPhone desde el mismo iPhone (Spacio AM, para Alma Control). Va incluido al final de protocol.rs de Device Hub por
// preparar-rust.py. Device Hub solo revisa si están los servicios de desarrollador; esto, si faltan y la app dejó las piezas
// de apoyo de Apple, pide su firma para este aparato y las instala con idevice (services::cryptexd, MIT) por el mismo túnel.
// Nunca lo hace solo: sin carpeta (alma_preparar_carpeta) responde lo mismo que Device Hub.
mod alma_preparar {
    use std::{
        ffi::{CStr, c_char},
        path::PathBuf,
        sync::{
            Mutex,
            atomic::{AtomicI32, Ordering},
        },
        time::Duration,
    };

    use idevice::{
        IdeviceError, RsdService as _,
        services::cryptexd::{Cryptex1Assets, CryptexdClient, CryptexdError, install_ddi, installed_ddi},
    };
    use tokio::time::{sleep, timeout};

    use super::{
        DeveloperReady, INDIGO_HID_SERVICE, ORIENTATION_SERVICE, PublicFailure, RsdHandshake, SCREENSHOT_SERVICE,
        UNIVERSAL_HID_SERVICE, developer_image_incompatible, tcp, verify_developer_readiness,
    };

    /// Lo que Alma necesita para ver y tocar (run_png_input_probe), en el orden de los bits de FALTAN.
    const NECESITA: [&str; 4] = [SCREENSHOT_SERVICE, UNIVERSAL_HID_SERVICE, INDIGO_HID_SERVICE, ORIENTATION_SERVICE];

    static CARPETA: Mutex<Option<PathBuf>> = Mutex::new(None);
    /// 0 nada · 1 instalando · 2 instaladas · -1 tardó · -2 piezas malas · -3 Apple no firmó · -4 el iPhone las rechazó · -5 se cortó
    /// · -6 quedaron instaladas y aun así falta algo para ver o tocar · -7 el iPhone no abre la puerta para instalarlas
    static ESTADO: AtomicI32 = AtomicI32::new(0);
    /// Qué le falta a este iPhone (1 pantalla · 2 toques · 4 teclas · 8 giro) y el número del último error, para el Diagnóstico.
    static FALTAN: AtomicI32 = AtomicI32::new(0);
    static ERROR: AtomicI32 = AtomicI32::new(0);

    /// La carpeta con las piezas de apoyo ya revisadas por la app. Nulo la olvida.
    ///
    /// # Safety
    /// `ruta` es nulo o un texto C que vive durante la llamada.
    #[unsafe(no_mangle)]
    pub unsafe extern "C" fn alma_preparar_carpeta(ruta: *const c_char) -> bool {
        let nueva = if ruta.is_null() {
            None
        } else {
            // SAFETY: lo promete quien llama.
            match unsafe { CStr::from_ptr(ruta) }.to_str() {
                Ok(s) if !s.is_empty() => Some(PathBuf::from(s)),
                _ => return false,
            }
        };
        let Ok(mut c) = CARPETA.lock() else { return false };
        *c = nueva;
        true
    }

    /// Qué pasó la última vez (los números de ESTADO).
    #[unsafe(no_mangle)]
    pub extern "C" fn alma_preparar_estado() -> i32 {
        ESTADO.load(Ordering::Relaxed)
    }

    /// Los bits de FALTAN.
    #[unsafe(no_mangle)]
    pub extern "C" fn alma_preparar_faltan() -> i32 {
        FALTAN.load(Ordering::Relaxed)
    }

    /// El número del último error al instalar: categoría x 1000 + detalle. 0 = ninguno.
    #[unsafe(no_mangle)]
    pub extern "C" fn alma_preparar_error() -> i32 {
        ERROR.load(Ordering::Relaxed)
    }

    pub(super) fn faltan(h: &RsdHandshake) -> i32 {
        (0..NECESITA.len()).filter(|&i| !h.services.contains_key(NECESITA[i])).map(|i| 1 << i).sum()
    }

    /// Saluda otra vez hasta que estén todos los servicios: los nuevos solo salen en un saludo nuevo.
    async fn espera(adapter: &mut tcp::handle::AdapterHandle, handshake: &mut RsdHandshake, rsd_port: u16, veces: u32) -> bool {
        for _ in 0..veces {
            sleep(Duration::from_secs(1)).await;
            let nuevo = timeout(Duration::from_secs(10), async {
                let s = adapter.connect(rsd_port).await.ok()?;
                RsdHandshake::new(s).await.ok()
            })
            .await;
            if let Ok(Some(h)) = nuevo {
                FALTAN.store(faltan(&h), Ordering::Relaxed);
                *handshake = h;
                if faltan(handshake) == 0 {
                    return true;
                }
            }
        }
        false
    }

    fn numero(e: &IdeviceError) -> i32 {
        ERROR.store(e.code() * 1000 + e.sub_code(), Ordering::Relaxed);
        match e {
            IdeviceError::Cryptexd(CryptexdError::BadDdiBundle(_)) | IdeviceError::BadBuildManifest => -2,
            IdeviceError::Cryptexd(CryptexdError::MissingField("Cryptex1,Ticket" | "(TSS response)"))
            | IdeviceError::Http(_)
            | IdeviceError::UnexpectedResponse(_) => -3,
            IdeviceError::Cryptexd(_) => -4,
            _ => -5,
        }
    }

    /// En lugar de verify_developer_readiness. Después de instalar, los servicios nuevos se leen con otro saludo RSD.
    pub(super) async fn listo(
        adapter: &mut tcp::handle::AdapterHandle,
        handshake: &mut RsdHandshake,
        rsd_port: u16,
    ) -> Result<DeveloperReady, PublicFailure> {
        ESTADO.store(0, Ordering::Relaxed);
        ERROR.store(0, Ordering::Relaxed);
        FALTAN.store(faltan(handshake), Ordering::Relaxed);
        // Un iPhone de verdad (iOS 27.0.1, 1-ene-2027) contesta que ya tiene la imagen sin traer los servicios: creerle era no
        // instalar nunca. Está listo solo si además están los servicios.
        let falla = match verify_developer_readiness(adapter, handshake).await {
            Ok(listo) if faltan(handshake) == 0 => return Ok(listo),
            Ok(_) => developer_image_incompatible(),
            Err(f) if f.code == "developer_image_unavailable" => f,
            Err(f) => return Err(f),
        };
        if !handshake.services.contains_key(CryptexdClient::rsd_service_name().as_ref()) {
            ESTADO.store(-7, Ordering::Relaxed);
            return Err(falla);
        }
        // Desde iOS 26.4 las piezas son un Cryptex: pueden estar instaladas aunque el montador de imágenes no las cuente. Recién
        // encendido el iPhone, sus servicios tardan unos segundos en salir.
        if matches!(timeout(Duration::from_secs(20), installed_ddi(adapter, handshake)).await, Ok(Ok(Some(_))))
            && (faltan(handshake) == 0 || espera(adapter, handshake, rsd_port, 5).await)
        {
            return Ok(DeveloperReady);
        }
        let Some(carpeta) = CARPETA.lock().ok().and_then(|c| c.clone()) else {
            return Err(falla);
        };
        ESTADO.store(1, Ordering::Relaxed);
        let hecho = timeout(Duration::from_secs(180), async {
            let piezas = Cryptex1Assets::load(&carpeta).await?;
            install_ddi(adapter, handshake, &piezas).await
        })
        .await;
        match hecho {
            Ok(Ok(_)) => {}
            Ok(Err(e)) => {
                ESTADO.store(numero(&e), Ordering::Relaxed);
                return Err(falla);
            }
            Err(_) => {
                ESTADO.store(-1, Ordering::Relaxed);
                return Err(falla);
            }
        }
        if espera(adapter, handshake, rsd_port, 15).await {
            ESTADO.store(2, Ordering::Relaxed);
            return Ok(DeveloperReady);
        }
        ESTADO.store(-6, Ordering::Relaxed);
        Err(falla)
    }

    #[cfg(test)]
    mod pruebas {
        use super::*;

        fn saludo(tiene: &[&str]) -> RsdHandshake {
            let uno = idevice::rsd::RsdService { entitlement: String::new(), port: 1, uses_remote_xpc: true, features: None, service_version: None };
            RsdHandshake {
                services: tiene.iter().map(|n| ((*n).to_string(), uno.clone())).collect(),
                protocol_version: 2,
                properties: std::collections::HashMap::new(),
                uuid: String::new(),
            }
        }

        #[test]
        fn dice_que_falta() {
            assert_eq!(faltan(&saludo(&[])), 15);
            assert_eq!(faltan(&saludo(&NECESITA)), 0);
            assert_eq!(faltan(&saludo(&[SCREENSHOT_SERVICE])), 14);
            assert_eq!(faltan(&saludo(&[UNIVERSAL_HID_SERVICE, INDIGO_HID_SERVICE, ORIENTATION_SERVICE])), 1);
        }
    }
}
