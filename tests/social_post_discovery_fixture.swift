import Foundation

@main
enum SocialPostDiscoveryFixture {
    static func main() async throws {
        let source = URL(string: "https://x.com/qa/status/144")!
        let alias = URL(string: "https://www.twitter.com/qa/status/144/?tracking=1#ignored")!
        precondition(SocialPostDiscovery.normalizedPermalink(alias) == source)
        for invalid in ["http://x.com/qa/status/144", "https://x.com:443/qa/status/144",
                        "https://x.com.evil.invalid/qa/status/144", "https://name@x.com/qa/status/144",
                        "https://x.com/qa/status/144/photo/1"] {
            precondition(SocialPostDiscovery.normalizedPermalink(URL(string: invalid)!) == nil)
        }
        func tile(_ number: Int, _ image: String, extra: String = "") -> String {
            """
            <div><div><img src="\(image)"></div>
            <a href="/qa/status/144/photo/\(number)">View photo</a>\(extra)</div>
            """
        }
        func discover(_ html: String) -> [String] {
            SocialPostDiscovery.photos(in: Data(html.utf8), source: source)
        }
        let first = "https://pbs.twimg.com/media/fixture_a?format=jpg&name=large"
        let second = "https://pbs.twimg.com/media/fixture_b.jpg"
        let one = tile(1, first), two = tile(2, second)
        precondition(discover("<article>\(two)\(one)</article>") == [
            "https://pbs.twimg.com/media/fixture_a?format=jpg&name=orig", second + "?name=orig"
        ])
        precondition(discover("<article>\(one)<blockquote>\(two)</blockquote></article>").count == 1)
        precondition(discover("<article>\(one)</article><article>\(two)</article>").isEmpty)
        precondition(discover("<article>\(one)\(one)</article>").isEmpty)
        precondition(discover("<article>\(two)</article>").isEmpty)
        precondition(discover("<article>\(one)\(tile(3, second))</article>").isEmpty)
        precondition(discover("<article>\(tile(1, first, extra: "<a href='/unrelated'>x</a>"))</article>").isEmpty)
        precondition(discover("<article>\(tile(1, first, extra: "<article></article>"))</article>").isEmpty)
        precondition(discover("<article>\(tile(1, first + "&token=bad"))</article>").isEmpty)
        precondition(discover("<article>\(tile(1, "https://example.invalid/media/a.jpg"))</article>").isEmpty)
        print("Inert X post discovery fixture passed")

        if CommandLine.arguments.dropFirst().contains("--live") {
            let nasa = URL(string: "https://x.com/NASAHubble/status/2125612514285146264")!
            let photos = try await SocialPostDiscovery.find(nasa)
            print(photos)
            precondition(photos == ["HX-xRqfW4AIqOnw", "HX-xSw-WoAA6ueL", "HX-xT37WwAEjoqa"].map {
                "https://pbs.twimg.com/media/\($0)?format=jpg&name=orig"
            })
        }
    }
}
