// Puente a Objective-C para poner la escucha del micrófono (TapSeguro.swift). installTap lanza una NSException si el formato
// no es el del micrófono o si iOS está cambiando la ruta del audio, y Swift no puede atraparla: la app se cerraba.
// Solo Foundation: el puente lo ven todos los archivos de Swift y traer AVFoundation aquí hace lento al compilador.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Corre `bloque` y, si lanza una NSException, la atrapa: devuelve NO (y el motivo) en vez de cerrar la app.
/// Úsalo solo desde TapSeguro.
BOOL AlmaIntentar(NS_NOESCAPE void (^bloque)(void), NSString *_Nullable *_Nullable motivo);

NS_ASSUME_NONNULL_END
