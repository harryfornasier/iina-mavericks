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
let plain: AnyClass = objc_allocateClassPair(NSObject.self, "PlainSubclass", 64)!
objc_registerClassPair(plain)
memset(object_getIndexedIvars(plain)!, 0xff, 64)
check((plain as! NSObject.Type).init().isKind(of: NSObject.self), "still makes Objective-C subclasses")
