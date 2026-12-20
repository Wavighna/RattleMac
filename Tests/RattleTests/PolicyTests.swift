import Foundation
import Testing

@testable import Rattle

@Test func navigation() {
    #expect(Address.resolve("example.org")?.scheme == "https")
    #expect(Address.resolve("localhost:8080")?.port == 8080)
    #expect(Address.resolve("http://127.0.0.1:3333/abc")?.path == "/abc")
    #expect(Address.resolve("a+b c")?.absoluteString.contains("%2B") == true)
    for invalid in [
        "file:///etc/passwd", "javascript:alert(1)", "https://user:password@example.org", "http://",
        "http://localhost:99999", "/tmp/file",
    ] {
        #expect(Address.resolve(invalid) == nil)
    }
}

@Test func budget() {
    var p = SleepPolicy()
    #expect(!p.due(live: 4, age: 120))
    #expect(p.due(live: 5, age: 6))
    #expect(p.due(live: 2, age: 301))
    p.pressure = true
    #expect(p.budget == 2)
    #expect(p.due(live: 3, age: 2))
    p.enabled = false
    #expect(!p.due(live: 50, age: 600))
}
