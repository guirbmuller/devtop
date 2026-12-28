import XCTest
@testable import Engine

final class StackSuggestTests: XCTestCase {
    var root = ""

    override func setUp() {
        root = NSTemporaryDirectory() + "stack-suggest-\(UUID().uuidString)"
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: root)
    }

    func write(_ path: String, _ text: String) throws {
        let file = root + "/" + path
        try FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent,
                                                withIntermediateDirectories: true)
        try text.write(toFile: file, atomically: true, encoding: .utf8)
    }

    func testRailsGemfileWithSidekiqSuggestsAWorker() throws {
        try write("bin/rails", "")
        try write("Gemfile", "gem 'rails'\ngem 'sidekiq', '~> 7.0'\n")

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web", "sidekiq"])
        XCTAssertTrue(try XCTUnwrap(parts.first).command.hasPrefix("bin/rails server"))
        let worker = try XCTUnwrap(parts.first { $0.name == "sidekiq" })
        XCTAssertEqual(worker.command, "bundle exec sidekiq")
        XCTAssertNil(worker.port)
    }

    func testRailsWithParenthesizedGemDeclaration() throws {
        try write("bin/rails", "")
        try write("Gemfile", "  gem(\"sidekiq\")\n")
        let parts = StackSuggest.parts(root: root, registry: nil)
        XCTAssertEqual(parts.map(\.name), ["web", "sidekiq"])
    }

    func testRailsLockfileDirectSidekiqDependencySuggestsAWorker() throws {
        try write("bin/rails", "")
        try write("Gemfile", "gem \"rails\"\n")
        try write("Gemfile.lock", """
        GEM
          specs:
            rails (8.0.0)
            sidekiq (7.3.0)
        DEPENDENCIES
          rails
          sidekiq (~> 7.3)
        BUNDLED WITH
          2.6.2
        """)

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web", "sidekiq"])
        let worker = try XCTUnwrap(parts.first { $0.name == "sidekiq" })
        XCTAssertEqual(worker.command, "bundle exec sidekiq")
    }

    func testRailsWithoutSidekiqOnlySuggestsTheWebPart() throws {
        try write("bin/rails", "")
        try write("Gemfile", "gem 'rails'\n")

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web"])
    }

    func testCommentAndSimilarlyNamedGemDoNotSuggestSidekiq() throws {
        try write("bin/rails", "")
        try write("Gemfile", "# gem 'sidekiq'\ngem 'sidekiq-pro'\n")

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web"])
    }

    func testTransitiveLockfileSpecDoesNotSuggestSidekiq() throws {
        try write("bin/rails", "")
        try write("Gemfile", "gem 'rails'\n")
        try write("Gemfile.lock", """
        GEM
          specs:
            rails (8.0.0)
            sidekiq (7.3.0)
        DEPENDENCIES
          rails
        BUNDLED WITH
          2.6.2
        """)

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web"])
    }

    func testProcfileRemainsAuthoritativeWhenSidekiqIsDeclared() throws {
        try write("bin/rails", "")
        try write("Gemfile", "gem 'rails'\ngem 'sidekiq'\n")
        try write("Procfile.dev", "web: bin/rails server\n")

        let parts = StackSuggest.parts(root: root, registry: nil)

        XCTAssertEqual(parts.map(\.name), ["web"])
        XCTAssertEqual(try XCTUnwrap(parts.first).command, "bin/rails server")
    }
}
