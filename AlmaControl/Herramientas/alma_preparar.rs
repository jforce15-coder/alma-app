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
        IdeviceError,
        services::cryptexd::{Cryptex1Assets, CryptexdError, install_ddi, installed_ddi},
    };
    use tokio::time::{sleep, timeout};

    use super::{
        DeveloperReady, PublicFailure, RsdHandshake, SCREENSHOT_SERVICE, tcp, verify_developer_readiness,
    };

    static CARPETA: Mutex<Option<PathBuf>> = Mutex::new(None);
    /// 0 nada · 1 instalando · 2 instaladas · -1 tardó · -2 piezas malas · -3 Apple no firmó · -4 el iPhone las rechazó · -5 se cortó
    static ESTADO: AtomicI32 = AtomicI32::new(0);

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

    fn numero(e: &IdeviceError) -> i32 {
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
        let falla = match verify_developer_readiness(adapter, handshake).await {
            Ok(listo) => return Ok(listo),
            Err(f) if f.code == "developer_image_unavailable" => f,
            Err(f) => return Err(f),
        };
        // Desde iOS 26.4 las piezas son un Cryptex: pueden estar instaladas aunque el montador de imágenes no las cuente.
        if handshake.services.contains_key(SCREENSHOT_SERVICE)
            && matches!(timeout(Duration::from_secs(20), installed_ddi(adapter, handshake)).await, Ok(Ok(Some(_))))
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
        for _ in 0..10 {
            sleep(Duration::from_secs(1)).await;
            let nuevo = timeout(Duration::from_secs(10), async {
                let s = adapter.connect(rsd_port).await.ok()?;
                RsdHandshake::new(s).await.ok()
            })
            .await;
            if let Ok(Some(h)) = nuevo
                && h.services.contains_key(SCREENSHOT_SERVICE)
            {
                *handshake = h;
                ESTADO.store(2, Ordering::Relaxed);
                return Ok(DeveloperReady);
            }
        }
        ESTADO.store(-5, Ordering::Relaxed);
        Err(falla)
    }
}
