// Ver TapSeguroObjC.h: la NSException de installTap se atrapa aquí y se vuelve un NO.
#import "TapSeguroObjC.h"

BOOL AlmaPonerEscucha(AVAudioNode *nodo, AVAudioNodeBus bus, AVAudioFrameCount buffer, AVAudioFormat *formato,
                      AVAudioNodeTapBlock bloque, NSString **motivo) {
    @try {
        [nodo installTapOnBus:bus bufferSize:buffer format:formato block:bloque];
        return YES;
    } @catch (NSException *e) {
        if (motivo) { *motivo = [NSString stringWithFormat:@"%@: %@", e.name, e.reason ?: @""]; }
        return NO;
    }
}
