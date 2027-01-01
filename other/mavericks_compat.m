// Symbols that the bundled libraries import but OS X 10.9 doesn't have.
//
// Built into libmavericks.dylib by patch_libs_for_mavericks.sh. The library
// re-exports CoreText, CoreFoundation, Foundation, libobjc and libSystem, so a
// library that is pointed at it instead of one of those still finds everything
// else. redirect_frameworks.py does the pointing.

#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <stddef.h>
#import <stdlib.h>
#import <string.h>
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
// and adds the class to its tables. See realizeClass in objc4-551.1. That isn't
// enough: the runtime finds the class that belongs to a metaclass by searching
// the class lists of all images, and a class built at run time is in none of
// them. If it can't find one it aborts ("no class for metaclass"), for example
// when key-value observing asks for a missing class method. So also register the
// class like objc_registerClassPair does, which makes it available by name too.
enum { rwRealized = 1u << 31, rwConstructing = 1 << 26, rwConstructed = 1 << 25 };

// Flags of a realized class: the first field of its class_rw_t
static uint32_t *runtimeFlags(Class cls) {
  uintptr_t data = ((__bridge uintptr_t *)cls)[4];
  return (uint32_t *)(data & 0x00007ffffffffff8);
}

static void registerRealizedClass(Class cls) {
  Class meta = object_getClass((id)cls);
  uint32_t *flags = runtimeFlags(cls), *metaFlags = runtimeFlags(meta);
  if (!(*flags & rwRealized) || !(*metaFlags & rwRealized)) return;
  if ((*flags | *metaFlags) & rwConstructed) return;
  // objc_registerClassPair only accepts classes that are under construction
  __sync_fetch_and_or(flags, rwConstructing);
  __sync_fetch_and_or(metaFlags, rwConstructing);
  objc_registerClassPair(cls);
}

__attribute__((visibility("default")))
Class iina_read_class_pair(Class cls, const void *info) __asm("_objc_readClassPair");

Class iina_read_class_pair(Class cls, const void *info) {
  static Class (*original)(Class, const void *);
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    void *libobjc = dlopen("/usr/lib/libobjc.A.dylib", RTLD_LAZY | RTLD_NOLOAD);
    if (libobjc) original = (Class (*)(Class, const void *))dlsym(libobjc, "objc_readClassPair");
  });
  if (original && !getenv("IINA_TEST_RUNTIME_PATCH")) return original(cls, info);
  // All classes have -class, so this doesn't reach +resolveInstanceMethod:,
  // which would initialize the class too early.
  class_getInstanceMethod(cls, @selector(class));
  registerRealizedClass(cls);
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

// MARK: - Subclasses of Swift classes made at run time

// Key-value observing, which bindings use, gives an object a new subclass that
// is made at run time. Calls to Swift methods go through a table that follows
// the Objective-C part of the class. The runtime of 10.9 doesn't know about it
// and makes subclasses without one, so the next call to a Swift method crashes.
// Newer runtimes copy the table, see alloc_class_for_subclass in objc4. Do the
// same. libarclite used to patch these functions too.

// Start of every class in the ABI of Swift on 64-bit systems
struct swift_class {
  void *isa, *superclass, *cache[2];
  uintptr_t data;  // The low bits are set for Swift classes
  uint32_t flags, instanceAddressPoint, instanceSize;
  uint16_t instanceAlignMask, reserved;
  uint32_t classSize, classAddressPoint;
  void *description;  // NULL in classes made at run time
};
enum { objcPartSize = offsetof(struct swift_class, flags), swiftBits = 3 };
_Static_assert(objcPartSize == 40, "Unexpected class layout");

static Class (*initializeClassPair)(Class superclass, const char *name, Class cls, Class meta);
static Class (*originalAllocate)(Class, const char *, size_t);
static void *(*originalIndexedIvars)(id);
static void (*originalDispose)(Class);

// For tests
__attribute__((visibility("default"))) int iina_swift_subclass_count = 0;

static struct swift_class *asSwiftClass(Class cls) {
  struct swift_class *result = (__bridge struct swift_class *)cls;
  return result && (result->data & swiftBits) ? result : NULL;
}

static Class allocateClassPair(Class superclass, const char *name, size_t extraBytes) {
  // Messaging the class makes sure that the runtime has set it up
  struct swift_class *parent = superclass ? asSwiftClass([superclass class]) : NULL;
  if (!parent) return originalAllocate(superclass, name, extraBytes);

  Class superMeta = object_getClass(superclass);
  char *memory = calloc(1, parent->classSize + extraBytes);
  char *meta = calloc(1, class_getInstanceSize(object_getClass((id)superMeta)) + extraBytes);
  if (!memory || !meta) abort();
  struct swift_class *cls = (struct swift_class *)(memory + parent->classAddressPoint);
  size_t before = parent->classAddressPoint, after = parent->classSize - before;
  memcpy(memory, (char *)parent - before, before);
  memcpy((char *)cls + objcPartSize, (char *)parent + objcPartSize, after - objcPartSize);
  cls->description = NULL;

  Class result = initializeClassPair(superclass, name, (__bridge Class)(void *)cls, (__bridge Class)(void *)meta);
  if (!result) {
    free(memory);
    free(meta);
    return Nil;
  }
  cls->data |= parent->data & swiftBits;
  iina_swift_subclass_count++;
  return result;
}

// The extra bytes of a class come after the Swift part
static void *indexedIvars(id object) {
  if (object && class_isMetaClass(object_getClass(object))) {
    struct swift_class *cls = asSwiftClass((Class)object);
    if (cls) return (char *)cls + cls->classSize - cls->classAddressPoint;
  }
  return originalIndexedIvars(object);
}

static void disposeClassPair(Class cls) {
  // The runtime would free the wrong address, so leak the few classes made above
  struct swift_class *swiftClass = asSwiftClass(cls);
  if (swiftClass && !swiftClass->description) return;
  originalDispose(cls);
}

static void *replacementFor(const char *symbol) {
  if (strcmp(symbol, "_objc_allocateClassPair") == 0) return (void *)allocateClassPair;
  if (strcmp(symbol, "_object_getIndexedIvars") == 0) return (void *)indexedIvars;
  if (strcmp(symbol, "_objc_disposeClassPair") == 0) return (void *)disposeClassPair;
  return NULL;
}

// Point the image's imports of the functions above at the replacements
static void patchImage(const struct mach_header *header, intptr_t slide) {
  Dl_info self, image;
  if (header->magic != MH_MAGIC_64) return;
  if (dladdr((void *)patchImage, &self) && self.dli_fbase == header) return;
  if (dladdr(header, &image) && image.dli_fname && strstr(image.dli_fname, "/libobjc.")) return;

  const struct segment_command_64 *linkedit = NULL;
  const struct symtab_command *symtab = NULL;
  const struct dysymtab_command *dysymtab = NULL;
  const struct load_command *first = (const void *)((const struct mach_header_64 *)header + 1), *command = first;
  for (uint32_t i = 0; i < header->ncmds; i++, command = (const void *)((const char *)command + command->cmdsize)) {
    if (command->cmd == LC_SYMTAB) symtab = (const void *)command;
    if (command->cmd == LC_DYSYMTAB) dysymtab = (const void *)command;
    if (command->cmd == LC_SEGMENT_64 && strcmp(((const struct segment_command_64 *)command)->segname, SEG_LINKEDIT) == 0)
      linkedit = (const void *)command;
  }
  if (!linkedit || !symtab || !dysymtab || !dysymtab->nindirectsyms) return;
  const char *file = (const char *)(linkedit->vmaddr - linkedit->fileoff + slide);
  const struct nlist_64 *symbols = (const void *)(file + symtab->symoff);
  const uint32_t *indirect = (const void *)(file + dysymtab->indirectsymoff);

  command = first;
  for (uint32_t i = 0; i < header->ncmds; i++, command = (const void *)((const char *)command + command->cmdsize)) {
    const struct segment_command_64 *segment = (const void *)command;
    // Newer systems also have __DATA_CONST, which can't be written to
    if (command->cmd != LC_SEGMENT_64 || strcmp(segment->segname, SEG_DATA) != 0) continue;
    const struct section_64 *section = (const void *)(segment + 1);
    for (uint32_t j = 0; j < segment->nsects; j++, section++) {
      uint32_t type = section->flags & SECTION_TYPE;
      if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS) continue;
      void **pointers = (void **)(section->addr + slide);
      for (uint64_t k = 0; k < section->size / sizeof(void *); k++) {
        uint32_t index = indirect[section->reserved1 + k];
        if (index & (INDIRECT_SYMBOL_LOCAL | INDIRECT_SYMBOL_ABS)) continue;
        void *replacement = replacementFor(file + symtab->stroff + symbols[index].n_un.n_strx);
        if (replacement) pointers[k] = replacement;
      }
    }
  }
}

__attribute__((constructor))
static void patchRuntime(void) {
  void *libobjc = dlopen("/usr/lib/libobjc.A.dylib", RTLD_LAZY | RTLD_NOLOAD);
  if (!libobjc) return;
  // A runtime that has this function knows about Swift
  if (dlsym(libobjc, "objc_readClassPair") && !getenv("IINA_TEST_RUNTIME_PATCH")) return;
  initializeClassPair = (Class (*)(Class, const char *, Class, Class))dlsym(libobjc, "objc_initializeClassPair");
  originalAllocate = (Class (*)(Class, const char *, size_t))dlsym(libobjc, "objc_allocateClassPair");
  originalIndexedIvars = (void *(*)(id))dlsym(libobjc, "object_getIndexedIvars");
  originalDispose = (void (*)(Class))dlsym(libobjc, "objc_disposeClassPair");
  if (!initializeClassPair || !originalAllocate || !originalIndexedIvars || !originalDispose) return;
  _dyld_register_func_for_add_image(patchImage);
}
