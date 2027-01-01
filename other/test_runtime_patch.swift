// Checks that libmavericks makes working subclasses of Swift classes at run time,
// as key-value observing does. Run by test_runtime_patch.sh.
import Foundation
import ObjectiveC

class Base: NSObject {
  var number = 1
  @inline(never) func describe() -> String { return "base \(number)" }
}

final class Token {
  static var freed = 0
  deinit { Token.freed += 1 }
}

class Derived: Base {
  let token = Token()
  var text = "text"
  @inline(never) override func describe() -> String { return "derived \(number) \(text)" }
  @inline(never) func extra() -> Int { return number * 2 }
}

setvbuf(stdout, nil, _IONBF, 0)

func check(_ condition: Bool, _ message: String) {
  print(condition ? "ok: \(message)" : "FAILED: \(message)")
  if !condition { exit(1) }
}

let handle = dlopen(nil, RTLD_LAZY)
let count = dlsym(handle, "iina_swift_subclass_count")!.assumingMemoryBound(to: Int32.self)

func test(_ original: AnyClass, _ name: String) -> AnyClass {
  let before = count.pointee
  guard let cls: AnyClass = objc_allocateClassPair(original, name, 64) else { fatalError("no class") }
  check(count.pointee == before + 1, "\(name) was made by libmavericks")
  objc_registerClassPair(cls)
  let extra = object_getIndexedIvars(cls)!
  memset(extra, 0xff, 64)
  return cls
}

autoreleasepool {
  let object: Derived = Derived()
  let first = test(Derived.self, "FirstSubclass")
  object_setClass(object, first)
  let base: Base = object
  check(base.describe() == "derived 1 text", "calls overridden method")
  object.number = 21
  check(object.extra() == 42, "calls method of the subclass")
  check((object as Any) is Derived, "can be cast")
  check("\(type(of: object))" == "Derived", "has the original type")
  let second = test(first, "SecondSubclass")
  object_setClass(object, second)
  check(base.describe() == "derived 21 text", "works for a subclass of a subclass")
  objc_disposeClassPair(second)
}
check(Token.freed == 1, "frees its properties")

// A realized class that isn't registered, as objc_readClassPair gets from Swift on 10.9
typealias ReadClassPair = @convention(c) (AnyClass, UnsafeRawPointer?) -> AnyClass
let library = dlopen(CommandLine.arguments[1], RTLD_LAZY | RTLD_NOLOAD)
let symbol = dlsym(library, "objc_readClassPair")!
var owner = Dl_info()
check(dladdr(symbol, &owner) != 0 && String(cString: owner.dli_fname).contains("libmavericks"),
      "objc_readClassPair is the one of libmavericks")
let unregistered: AnyClass = objc_allocateClassPair(NSObject.self, "UnregisteredClass", 0)!
for cls in [unregistered, object_getClass(unregistered)!] as [AnyClass] {
  // Swift may wrap the class, so get the address of the class itself
  let pointer = Unmanaged.passUnretained(cls as AnyObject).toOpaque().assumingMemoryBound(to: UInt.self)
  let data = pointer[4] & 0x00007ffffffffff8
  UnsafeMutablePointer<UInt32>(bitPattern: data)!.pointee &= ~(1 << 26)
}
check(objc_getClass("UnregisteredClass") == nil, "class isn't registered yet")
_ = unsafeBitCast(symbol, to: ReadClassPair.self)(unregistered, nil)
check(objc_getClass("UnregisteredClass") != nil, "objc_readClassPair registers the class")
check(class_getInstanceMethod(object_getClass(unregistered), NSSelectorFromString("noSuchMethod")) == nil,
      "can look up a missing class method")
check((unregistered as! NSObject.Type).init().isKind(of: NSObject.self), "can use the class")

let plain: AnyClass = objc_allocateClassPair(NSObject.self, "PlainSubclass", 64)!
objc_registerClassPair(plain)
memset(object_getIndexedIvars(plain)!, 0xff, 64)
check((plain as! NSObject.Type).init().isKind(of: NSObject.self), "still makes Objective-C subclasses")
