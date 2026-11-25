// Puente a Objective-C para poner la escucha del micrófono (TapSeguro.swift). installTap lanza una NSException si el formato
// no es el del micrófono o si iOS está cambiando la ruta del audio, y Swift no puede atraparla: la app se cerraba.
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Pone la escucha en `nodo`. Devuelve NO (y el motivo) en vez de cerrar la app si iOS la rechaza. Úsalo solo desde TapSeguro.
BOOL AlmaPonerEscucha(AVAudioNode *nodo, AVAudioNodeBus bus, AVAudioFrameCount buffer, AVAudioFormat *_Nullable formato,
                      AVAudioNodeTapBlock bloque, NSString *_Nullable *_Nullable motivo);

NS_ASSUME_NONNULL_END
