// Symbols that the prebuilt libraries import but OS X 10.9 doesn't have.
//
// Built into libmavericks.dylib by patch_libs_for_mavericks.sh. The library
// re-exports CoreText, CoreFoundation and Foundation, so a library that is pointed at it
// instead of one of those frameworks still finds everything else.

#import <CoreFoundation/CoreFoundation.h>

// CoreText, 10.10+. Used by libharfbuzz.
__attribute__((visibility("default"))) const CFStringRef kCTFontOpenTypeFeatureTag = CFSTR("CTFeatureOpenTypeTag");
__attribute__((visibility("default"))) const CFStringRef kCTFontOpenTypeFeatureValue = CFSTR("CTFeatureOpenTypeValue");

// The shared empty dictionary behind `@{}`, 10.11+. Used by libavdevice.
__attribute__((visibility("default"))) CFDictionaryRef iina_empty_dictionary __asm("___NSDictionary0__");

__attribute__((constructor)) static void createEmptyDictionary(void) {
  iina_empty_dictionary = CFDictionaryCreate(kCFAllocatorDefault, NULL, NULL, 0,
                                             &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}
