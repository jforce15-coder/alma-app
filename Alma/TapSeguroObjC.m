// Ver TapSeguroObjC.h: la NSException de installTap se atrapa aquí y se vuelve un NO.
#import "TapSeguroObjC.h"

BOOL AlmaIntentar(NS_NOESCAPE void (^bloque)(void), NSString **motivo) {
    @try {
        bloque();
        return YES;
    } @catch (NSException *e) {
        if (motivo) { *motivo = [NSString stringWithFormat:@"%@: %@", e.name, e.reason ?: @""]; }
        return NO;
    }
}
