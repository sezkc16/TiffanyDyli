#import <Foundation/Foundation.h>

__attribute__((constructor))
static void TiffanyInit(void) {
    NSLog(@"[TIFFANY] Dylib loaded");
}
