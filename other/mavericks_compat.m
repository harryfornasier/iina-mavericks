// Symbols that the bundled libraries import but OS X 10.9 doesn't have.
//
// Built into libmavericks.dylib by patch_libs_for_mavericks.sh. The library
// re-exports CoreText, CoreFoundation, Foundation, libobjc and libSystem, so a
// library that is pointed at it instead of one of those still finds everything
// else. redirect_frameworks.py does the pointing.

#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <stdlib.h>
#import <objc/runtime.h>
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

// Registers a class that was built at run time, 10.10+. libswiftCore calls it
// for every generic class. Older Xcodes came with a replacement in libarclite.
//
// On 10.9 looking up a method makes the runtime realize the class: it sets up
// the class, its metaclass and superclasses, adjusts instance variable offsets
// and adds the class to its tables. See realizeClass in objc4-551.1. Unlike
// the original this doesn't make the class available by name.
__attribute__((visibility("default")))
Class iina_read_class_pair(Class cls, const void *info) __asm("_objc_readClassPair");

Class iina_read_class_pair(Class cls, const void *info) {
  static Class (*original)(Class, const void *);
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    void *libobjc = dlopen("/usr/lib/libobjc.A.dylib", RTLD_LAZY | RTLD_NOLOAD);
    if (libobjc) original = (Class (*)(Class, const void *))dlsym(libobjc, "objc_readClassPair");
  });
  if (original) return original(cls, info);
  // All classes have -class, so this doesn't reach +resolveInstanceMethod:,
  // which would initialize the class too early.
  class_getInstanceMethod(cls, @selector(class));
  return cls;
}

// 10.12+. libfontconfig calls it to save its cache.
__attribute__((visibility("default")))
int iina_mkostemp(char *path, int flags) __asm("_mkostemp");

int iina_mkostemp(char *path, int flags) {
  int fd = mkstemp(path);
  if (fd >= 0 && (flags & O_CLOEXEC)) fcntl(fd, F_SETFD, FD_CLOEXEC);
  return fd;
}
