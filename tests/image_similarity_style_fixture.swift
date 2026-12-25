import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct ImageSimilarityStyleFixture {
    enum Subject: String, CaseIterable {
        case house, sailboat, tree
    }

    enum Style: String, CaseIterable {
        case outline, poster, print
    }

    @MainActor static func main() async throws {
        if CommandLine.arguments.count == 3 && CommandLine.arguments[2] == "--meaning" {
            try await checkLikeThisMeaning()
            return
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let vault = root.appendingPathComponent("Library")
        let search = VaultImageSearch(cacheRoot: root.appendingPathComponent("Features"))
        var captures: [(subject: Subject, style: Style, capture: Capture)] = []
        for style in Style.allCases {
            for subject in Subject.allCases {
                let title = "\(style.rawValue)-\(subject.rawValue)"
                let capture = try await save(title, subject: subject, style: style, root: root, vault: vault)
                captures.append((subject, style, capture))
            }
        }

        var styleFirst = 0, subjectFirst = 0, styleHits = 0, subjectHits = 0
        for anchor in captures {
            let matches = try await search.search(itemID: anchor.capture.id,
                file: URL(fileURLWithPath: anchor.capture.file!), vault: vault)
            let ids = matches.map(\.id)
            precondition(ids.count == 3 && Set(ids).count == 3 && !ids.contains(anchor.capture.id))
            let ranked = ids.map { id in captures.first { $0.capture.id == id }! }
            styleFirst += ranked.first?.style == anchor.style ? 1 : 0
            subjectFirst += ranked.first?.subject == anchor.subject ? 1 : 0
            styleHits += ranked.filter { $0.style == anchor.style }.count
            subjectHits += ranked.filter { $0.subject == anchor.subject }.count
            print("\(anchor.capture.title): \(matches.map(\.title).joined(separator: ", "))")
        }
        print("Same style, different subject: rank 1 \(styleFirst)/\(captures.count), top 3 \(styleHits)/\(captures.count * 2)")
        print("Same subject, different style: rank 1 \(subjectFirst)/\(captures.count), top 3 \(subjectHits)/\(captures.count * 2)")

        let anchor = captures[0]
        let file = URL(fileURLWithPath: anchor.capture.file!)
        let duplicate = try await save("Outline house duplicate", subject: anchor.subject, style: anchor.style,
                                       root: root, vault: vault)
        let beforeTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(beforeTrash.first?.id == duplicate.id)
        _ = try await VaultRPC.call("update", ["id": duplicate.id, "trashed": true], vault: vault)
        let afterTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(afterTrash.count == 3 && !afterTrash.contains { $0.id == duplicate.id })

        let composition = try await search.search(itemID: anchor.capture.id, file: file, vault: vault, mode: .composition)
        let inspectorVisual = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75).items
        let inspectorComposition = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75,
                                                                        mode: .composition).items
        precondition(inspectorVisual.count == 5 && Set(inspectorVisual.map(\.id)).count == 5)
        precondition(inspectorComposition.count == 5 && Set(inspectorComposition.map(\.id)).count == 5)
        precondition(Array(inspectorVisual.prefix(3).map(\.id)) == afterTrash.map(\.id))
        precondition(Array(inspectorComposition.prefix(3).map(\.id)) == composition.map(\.id))
        precondition(![inspectorVisual, inspectorComposition].flatMap { $0 }.contains {
            $0.id == anchor.capture.id || $0.id == duplicate.id
        })
        _ = try await VaultRPC.call("add_space", ["name": "Shared Space"], vault: vault)
        let firstID = inspectorVisual[0].id
        let updated = try await VaultRPC.call("update", ["id": firstID, "spaces": ["Shared Space"]], vault: vault)
        let decoded = try JSONDecoder().decode(Capture.self, from: updated)
        guard let space = decoded.space_ids?.first else { fatalError("Expected a stable Space ID") }
        let grouped = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75).items
        precondition(grouped.map(\.id) == inspectorVisual.map(\.id))
        precondition(grouped.filter { $0.isInSpace(space) }.map(\.id) == [firstID])
        precondition(SimilarCaptureSearch.visible(grouped, hidingSpace: space).map(\.id) == Array(grouped.dropFirst()).map(\.id))
        precondition(SimilarCaptureSearch.visible(grouped, hidingSpace: nil).map(\.id) == grouped.map(\.id))
        let outside = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75,
            imageFilters: ["exclude_space": space]).items
        precondition(outside.count == 5 && !outside.contains { $0.id == firstID })
        precondition(outside.prefix(4).map(\.id) == grouped.dropFirst().map(\.id))
        let firstMatch = inspectorVisual[0]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let originalDay = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(anchor.capture.created_at)))
        let firstDay = Int(originalDay.timeIntervalSince1970)
        _ = try await VaultRPC.call("set_capture_date", ["id": firstMatch.id, "created_at": firstDay,
                                                        "if_created_at": firstMatch.createdAt!], vault: vault)
        let sameDay = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75).items
        precondition(sameDay.first?.wasSavedSameDay(as: anchor.capture.created_at, calendar: calendar) == true)
        _ = try await VaultRPC.call("set_capture_date", ["id": firstMatch.id, "created_at": firstDay - 86_400,
                                                        "if_created_at": firstDay], vault: vault)
        let differentDay = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75).items
        precondition(differentDay.first?.wasSavedSameDay(as: anchor.capture.created_at, calendar: calendar) == false)
        precondition(differentDay.map(\.id) == inspectorVisual.map(\.id))
        let legacy = try JSONDecoder().decode(SmartSpace.Filters.self,
            from: JSONSerialization.data(withJSONObject: ["like_this": anchor.capture.id]))
        precondition(legacy.relatedCaptureFilter?.mode == .visual)
        _ = try await VaultRPC.call("add_smart_view", [
            "name": "Composition references",
            "filters": ["like_this": anchor.capture.id, "like_this_mode": "composition"]
        ], vault: vault)
        let stored = try await VaultRPC.call("smart_views", [:], vault: vault)
        let views = try JSONDecoder().decode([SmartSpace].self, from: stored)
        guard let filter = views.first?.filters.relatedCaptureFilter else {
            throw CocoaError(.fileReadCorruptFile)
        }
        precondition(filter.id == anchor.capture.id && filter.mode == .composition)
        let library = LibraryModel(vault: vault)
        library.relatedCaptureFilter = filter
        try await waitForRanks(library, expected: inspectorComposition.map(\.id))
        precondition(library.captureFilter["like_this_mode"] == "composition")
        library.relatedCaptureFilter = legacy.relatedCaptureFilter
        try await waitForRanks(library, expected: inspectorVisual.map(\.id))
        precondition(library.captureFilter["like_this_mode"] == nil)
        let other = inspectorVisual[1].id
        let comparison = SmartSpace.Filters(like_this: anchor.capture.id, like_this_references: [other],
            like_this_exclude_space: space, like_this_limit: 200)
        let settings = try JSONSerialization.jsonObject(with: JSONEncoder().encode(comparison.normalized))
        let saved = try await VaultRPC.call("add_smart_view", ["name": "Outside this board", "filters": settings], vault: vault)
        let restored = try JSONDecoder().decode(SmartSpace.self, from: saved)
        precondition(restored.filters == comparison)
        library.relatedCaptureFilter = restored.filters.relatedCaptureFilter
        let outsideBoard = try await SimilarCaptureSearch.matches(for: anchor.capture, vault: vault, threshold: 0.75,
            imageFilters: ["exclude_space": space], savedReferences: [other], imageLimit: 200).items.map(\.id)
        precondition(outsideBoard.count == 6 && !outsideBoard.contains(other) && !outsideBoard.contains(firstID))
        try await waitForRanks(library, expected: outsideBoard)
        let chips = try await library.quickSearchFilters(restored.filters, vault: vault)
        let quickRanks = try await library.rankQuickSearchImages([chips], query: "", vault: vault)
        precondition(quickRanks[0]["related_ids"] as? [String] == outsideBoard)
        _ = try await VaultRPC.call("update", ["id": other, "trashed": true], vault: vault)
        do {
            _ = try await library.rankQuickSearchImages([chips], query: "", vault: vault)
            preconditionFailure("An incomplete reference set must not run a broader or unexplained search.")
        } catch let missing as VaultImageSearch.UnavailableReferences {
            precondition(missing.ids == [other])
        }
        // Reopen the saved search without starting the live library's widget and reminder timers.
        library.relatedCaptureFilter = nil
        library.relatedCaptureFilter = restored.filters.relatedCaptureFilter
        try await waitForRanks(library, expected: [])
        precondition(library.unavailableReferences == [other])
        let original = restored.filters.relatedCaptureFilter!
        let remaining = original.removing([other])
        precondition(remaining?.id == anchor.capture.id && remaining?.referenceIDs.isEmpty == true)
        precondition(remaining?.excludedSpace == space && remaining?.imageLimit == 200)
        precondition(original.removing([anchor.capture.id])?.id == other)
        precondition(original.removing([anchor.capture.id, other]) == nil)
        _ = try await VaultRPC.call("update", ["id": other, "trashed": false], vault: vault)
        library.relatedCaptureFilter = nil
        library.relatedCaptureFilter = restored.filters.relatedCaptureFilter
        try await waitForRanks(library, expected: outsideBoard)
        precondition(library.unavailableReferences.isEmpty)
        library.relatedCaptureFilter = legacy.relatedCaptureFilter
        try await waitForRanks(library, expected: inspectorVisual.map(\.id))
        print("Restored multiple references and a Space exclusion in Library and Quick Search. Trashed references and legacy filters passed.")

        let liked = captures.first { candidate in
            candidate.capture.id != anchor.capture.id && !inspectorVisual.contains { $0.id == candidate.capture.id }
        }!.capture.id
        let disliked = captures.first { candidate in
            candidate.capture.id != anchor.capture.id && candidate.capture.id != liked
                && !inspectorComposition.contains { $0.id == candidate.capture.id }
        }!.capture.id
        _ = try await VaultRPC.call("update", ["id": liked, "preference": "like"], vault: vault)
        _ = try await VaultRPC.call("update", ["id": disliked, "preference": "dislike"], vault: vault)
        library.preference = "like"
        try await waitForRanks(library, expected: [liked])
        library.relatedCaptureFilter = filter
        library.preference = "dislike"
        try await waitForRanks(library, expected: [disliked])
        library.preference = nil
        try await waitForRanks(library, expected: inspectorComposition.map(\.id))
        print("Library ranks each preference before applying the Visual or Composition result limit.")
        let tagged = captures.first { candidate in
            candidate.capture.id != anchor.capture.id && !inspectorComposition.contains { $0.id == candidate.capture.id }
        }!.capture
        _ = try await VaultRPC.call("update", ["id": tagged.id, "tags": ["Fixture style"],
                                             "favorite": true], vault: vault)
        library.activeTags = ["Fixture style"]
        try await waitForRanks(library, expected: [tagged.id])
        library.activeTags = []
        library.scope = "favorites"
        try await waitForRanks(library, expected: [tagged.id])
        library.scope = "all"
        library.useMeaningInLibrary = false
        library.query = tagged.title
        try await waitForRanks(library, expected: [tagged.id])
        library.query = ""
        try await waitForRanks(library, expected: inspectorComposition.map(\.id))
        print("Library ranks within tag, Starred and Words filters before limiting the results.")

        if CommandLine.arguments.count == 3 {
            let helper = URL(fileURLWithPath: CommandLine.arguments[2])
            try checkAgents(helper: helper, vault: vault, anchorID: anchor.capture.id,
                                  expected: afterTrash.map(\.id), composition: composition.map(\.id),
                                  liked: liked, disliked: disliked)
        }
        try await checkExactCopyWinsCompositionTie(root: root, search: search)

        for index in 0..<16 {
            _ = try await save("Later candidate \(index)", subject: .tree, style: .poster, root: root, vault: vault)
        }
        let laterDuplicate = try await save("Later duplicate", subject: anchor.subject, style: anchor.style,
                                            root: root, vault: vault)
        let candidateData = try await VaultRPC.call("image_candidates", ["anchor": anchor.capture.id], vault: vault)
        let candidates = try JSONSerialization.jsonObject(with: candidateData) as! [[String: Any]]
        let candidateIDs = candidates.compactMap { $0["id"] as? String }
        precondition(candidateIDs.count > 24 && candidateIDs.firstIndex(of: laterDuplicate.id)! >= 24)
        for mode in [ImageSimilarityMode.visual, .composition] {
            let matches = try await search.search(itemID: anchor.capture.id, file: file, vault: vault, mode: mode)
            precondition(matches.count == 3 && matches.first?.id == laterDuplicate.id)
        }
        _ = try await VaultRPC.call("update", ["id": laterDuplicate.id, "trashed": true], vault: vault)
        let afterLaterTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(afterLaterTrash.count == 3 && !afterLaterTrash.contains { $0.id == laterDuplicate.id })

        let linked = try await save("Linked duplicate", subject: anchor.subject, style: anchor.style, root: root, vault: vault)
        let linkedFile = URL(fileURLWithPath: linked.file!)
        try FileManager.default.removeItem(at: linkedFile)
        try FileManager.default.createSymbolicLink(at: linkedFile, withDestinationURL: file)
        let withoutSymlink = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(!withoutSymlink.contains { $0.id == linked.id })
        print("Native image snapshots include later candidates and exclude trashed and symlinked files.")

        _ = try await VaultRPC.call("update", ["id": anchor.capture.id, "trashed": true], vault: vault)
        let afterAnchorTrash = try await search.search(itemID: anchor.capture.id, file: file, vault: vault)
        precondition(afterAnchorTrash.isEmpty)
        print("Native ranking discards matches when the anchor is in Trash.")
    }

    @MainActor private static func checkLikeThisMeaning() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let vault = root.appendingPathComponent("Library")
        let anchor = try await save("Anchor", subject: .house, style: .outline, root: root, vault: vault)
        for number in 1...6 {
            _ = try await save("Near \(number)", subject: .house, style: .outline, root: root, vault: vault)
        }
        let target = try await save("Distant style fixture", subject: .tree, style: .print, root: root, vault: vault)
        let library = LibraryModel(vault: vault)
        library.useMeaningInLibrary = true
        library.relatedCaptureFilter = .init(id: anchor.id, mode: .visual)
        for _ in 0..<200 {
            if !library.loading && library.items.count == 5 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        precondition(library.items.count == 5 && !library.items.contains { $0.id == target.id })
        library.query = "fixture design mood"
        try await waitForRanks(library, expected: [target.id])
        precondition(library.searchCounts?.words == 0 && library.searchCounts?.meaning == 1)
        library.resultSource = .words
        try await waitForRanks(library, expected: [])
        precondition(library.searchCounts?.meaning == 1)
        library.resultSource = .meaning
        try await waitForRanks(library, expected: [target.id])
        library.setMeaningThreshold(0.95)
        try await waitForRanks(library, expected: [])
        precondition(library.searchCounts?.meaning == 0)
        library.setMeaningThreshold(0.75)
        try await waitForRanks(library, expected: [target.id])
        print("Like This preserves a meaning-only image outside the unfiltered five, across toggles and threshold changes.")

        library.query = ""
        library.meaningFilter = "fixture design mood"
        try await waitForRanks(library, expected: [target.id])
        let saved = SmartSpace.Filters(meaning: "fixture design mood", like_this: anchor.id)
        let savedFilters = try await library.quickSearchFilters(saved, vault: vault)
        let filters = try await library.rankQuickSearchImages([savedFilters], query: "", vault: vault)
        precondition(filters[0]["related_ids"] as? [String] == [target.id])
        struct QuickResults: Decodable { let captures: [Capture] }
        let quick = try await VaultRPC.call("quick_search", ["chips": filters], vault: vault)
        let results = try JSONDecoder().decode(QuickResults.self, from: quick)
        precondition(results.captures.map(\.id) == [target.id])
        print("Library and Quick Search rank only images that satisfy an explicit Meaning filter.")

        _ = try await VaultRPC.call("update", ["id": target.id, "space": "Outside the top five",
            "tags": ["Fixture tag"], "favorite": true, "preference": "like"], vault: vault)
        let imageFilter: [String: Any] = ["like_this": anchor.id]
        let space: [String: Any] = ["space": "Outside the top five"]
        let tag: [String: Any] = ["tag": "Fixture tag"]
        let pinned: [String: Any] = ["pinned": true]
        let like: [String: Any] = ["preference": "like"]
        for (chips, query) in [([imageFilter, space], ""), ([tag, imageFilter], ""),
                               ([imageFilter, pinned], ""), ([like, imageFilter], ""),
                               ([imageFilter], "Distant style fixture"),
                               ([space, imageFilter, pinned, tag, like], "Distant style fixture")] {
            let ranked = try await library.rankQuickSearchImages(chips, query: query, vault: vault)
            let data = try await VaultRPC.call("quick_search", ["chips": ranked, "query": query], vault: vault)
            let response = try JSONDecoder().decode(QuickResults.self, from: data)
            precondition(response.captures.map(\.id) == [target.id])
        }
        print("Quick Search applies Space, tag, pin, preference, and typed words before image ranking.")
    }

    @MainActor private static func waitForRanks(_ library: LibraryModel, expected: [String]) async throws {
        for _ in 0..<200 {
            if !library.loading, library.items.map(\.id) == expected { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw LibraryFailure("Library similarity ranks did not match: \(library.items.map(\.id))")
    }

    @MainActor private static func checkExactCopyWinsCompositionTie(root: URL, search: VaultImageSearch) async throws {
        let vault = root.appendingPathComponent("Composition ties")
        let input = root.appendingPathComponent("solid colors", isDirectory: true)
        try FileManager.default.createDirectory(at: input, withIntermediateDirectories: true)
        var rows: [Capture] = []
        for (index, red) in [UInt8(0), 30, 70, 110, 150, 190, 0].enumerated() {
            let source = input.appendingPathComponent("\(index).png")
            if index == 6 {
                try FileManager.default.copyItem(at: input.appendingPathComponent("0.png"), to: source)
            } else {
                let pixels = [UInt8](repeating: red, count: 64 * 64)
                let provider = CGDataProvider(data: Data(pixels) as CFData)!
                let image = CGImage(width: 64, height: 64, bitsPerComponent: 8, bitsPerPixel: 8,
                                    bytesPerRow: 64, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                    provider: provider, decode: nil, shouldInterpolate: false,
                                    intent: .defaultIntent)!
                let writer = CGImageDestinationCreateWithURL(source as CFURL, UTType.png.identifier as CFString, 1, nil)!
                CGImageDestinationAddImage(writer, image, nil)
                precondition(CGImageDestinationFinalize(writer))
            }
        }
        let ids = (0...6).map { String(format: "%032d", $0 + 1) }
        let csv = input.appendingPathComponent("captures.csv")
        let lines = ["capture_id,type,title,asset_path"] + ids.enumerated().map {
            "\($0.element),image,Solid \($0.offset),\($0.offset).png"
        }
        try (lines.joined(separator: "\n") + "\n").write(to: csv, atomically: true, encoding: .utf8)
        _ = try await VaultRPC.call("csv_import", ["path": csv.path], vault: vault)
        for id in ids {
            let data = try await VaultRPC.call("read", ["id": id], vault: vault)
            rows.append(try JSONDecoder().decode(Capture.self, from: data))
        }
        let anchor = rows[0]
        let source = URL(fileURLWithPath: anchor.file!)
        let reader = try await search.search(itemID: anchor.id, file: source, vault: vault, mode: .composition)
        let inspector = try await SimilarCaptureSearch.matches(for: anchor, vault: vault, threshold: 0.75,
                                                                mode: .composition).items
        precondition(reader.map(\.id) == [ids[6], ids[1], ids[2]])
        precondition(inspector.map(\.id) == [ids[6], ids[1], ids[2], ids[3], ids[4]])
        print("Composition puts the exact copy first when six candidates tie at zero distance.")
    }

    private static func checkAgents(helper: URL, vault: URL, anchorID: String, expected: [String],
                                    composition: [String], liked: String, disliked: String) throws {
        func call(_ args: [String], request: [String: Any]? = nil) throws -> (Int32, [String: Any]) {
            let process = Process(), input = Pipe(), output = Pipe()
            process.executableURL = helper
            process.arguments = args + ["--vault", vault.path]
            process.standardInput = input
            process.standardOutput = output
            try process.run()
            if let request {
                try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: request))
                try input.fileHandleForWriting.write(contentsOf: Data("\n".utf8))
            }
            try input.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let response = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            return (process.terminationStatus, response)
        }

        func cli(_ preference: String? = nil, mode: String? = nil, reference: String? = nil,
                 excluding: String? = nil) throws -> [String: Any] {
            var args = ["capture", "similar", anchorID, "--json"]
            if let preference { args += ["--preference", preference] }
            if let mode { args += ["--mode", mode] }
            if let reference { args += ["--reference", reference] }
            if let excluding { args += ["--exclude-space", excluding] }
            let (status, response) = try call(args)
            precondition(status == 0 && response["ok"] as? Bool == true, "\(response)")
            return response["data"] as! [String: Any]
        }

        func mcp(_ arguments: [String: Any]) throws -> [String: Any] {
            let (status, response) = try call(["mcp", "serve"], request: [
                "jsonrpc": "2.0", "id": 1, "method": "tools/call",
                "params": ["name": "scrollable_find_similar_images", "arguments": arguments],
            ])
            precondition(status == 0)
            return (response["result"] as! [String: Any])["structuredContent"] as! [String: Any]
        }

        let unfiltered = try cli()
        precondition(unfiltered["model"] as? String == "apple-vision-r2")
        precondition((unfiltered["items"] as! [[String: Any]]).compactMap { $0["id"] as? String } == expected)
        let sameVisual = try cli(mode: "visual")
        precondition(NSDictionary(dictionary: unfiltered).isEqual(to: sameVisual))
        let byComposition = try cli(mode: "composition")
        precondition(byComposition["model"] as? String == "scrollable-composition-v1")
        precondition((byComposition["items"] as! [[String: Any]]).compactMap { $0["id"] as? String } == composition)
        let mcpComposition = try mcp(["id": anchorID, "mode": "composition"])
        precondition(NSDictionary(dictionary: byComposition).isEqual(to: mcpComposition["data"] as! [String: Any]))
        for (preference, id) in [("like", liked), ("dislike", disliked)] {
            let cliResult = try cli(preference)
            let mcpResult = try mcp(["id": anchorID, "preference": preference])
            precondition(mcpResult["ok"] as? Bool == true)
            precondition(NSDictionary(dictionary: cliResult).isEqual(to: mcpResult["data"] as! [String: Any]))
            let items = cliResult["items"] as! [[String: Any]]
            precondition(items.count == 1 && items[0]["id"] as? String == id
                        && items[0]["preference"] as? String == preference
                        && items[0]["uri"] as? String == "scrollable://open/\(id)")
            let encoded = try JSONSerialization.data(withJSONObject: items)
            precondition(encoded.range(of: Data(vault.path.utf8)) == nil)
            let cliStyle = try cli(preference, mode: "composition")
            let mcpStyle = try mcp(["id": anchorID, "preference": preference, "mode": "composition"])
            precondition(NSDictionary(dictionary: cliStyle).isEqual(to: mcpStyle["data"] as! [String: Any]))
            let selected = cliStyle["items"] as! [[String: Any]]
            precondition(selected.count == 1 && selected[0]["id"] as? String == id)
        }
        let joint = try cli(reference: expected[1], excluding: "Shared Space")
        let fromMCP = try mcp(["id": anchorID, "reference_ids": [expected[1]], "exclude_space": "Shared Space"])
        precondition(NSDictionary(dictionary: joint).isEqual(to: fromMCP["data"] as! [String: Any]))
        let matches = joint["items"] as! [[String: Any]]
        precondition(matches.count == 3 && matches.allSatisfy { hit in
            guard let id = hit["id"] as? String, let signals = hit["signals"] as? [String: Double] else { return false }
            return ![anchorID, expected[0], expected[1]].contains(id)
                && ["palette", "composition", "texture"].allSatisfy { signals[$0] != nil }
        })
        print("Bundled CLI and MCP matched native ranking, including multiple references and Space exclusions.")
    }

    private static func save(_ title: String, subject: Subject, style: Style, root: URL, vault: URL) async throws -> Capture {
        let file = root.appendingPathComponent("\(title).png")
        try draw(subject, style: style, to: file)
        let data = try await VaultRPC.call("save", ["title": title, "kind": "image", "file": file.path], vault: vault)
        return try JSONDecoder().decode(Capture.self, from: data)
    }

    private static func draw(_ subject: Subject, style: Style, to file: URL) throws {
        let canvas = CGRect(x: 0, y: 0, width: 240, height: 240)
        let context = CGContext(data: nil, width: 240, height: 240, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let ink: CGColor
        switch style {
        case .outline:
            context.setFillColor(gray: 0.96, alpha: 1)
            ink = CGColor(gray: 0.09, alpha: 1)
        case .poster:
            context.setFillColor(red: 0.24, green: 0.06, blue: 0.68, alpha: 1)
            ink = CGColor(red: 1, green: 0.76, blue: 0.05, alpha: 1)
        case .print:
            context.setFillColor(red: 0.83, green: 0.73, blue: 0.56, alpha: 1)
            ink = CGColor(red: 0.33, green: 0.15, blue: 0.09, alpha: 1)
        }
        context.fill(canvas)
        context.setFillColor(ink)
        context.setStrokeColor(ink)
        context.setLineWidth(style == .outline ? 2 : 4)
        context.setLineJoin(.round)
        if style == .print {
            for y in stride(from: 14, to: 228, by: 5) {
                for x in stride(from: 12 + (y % 2), to: 227, by: 7) {
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }

        func polygon(_ corners: [(CGFloat, CGFloat)]) {
            context.beginPath()
            context.addLines(between: corners.map { CGPoint(x: $0.0, y: $0.1) })
            context.closePath()
            context.drawPath(using: style == .outline ? .stroke : .fill)
        }

        switch subject {
        case .house:
            polygon([(56, 119), (120, 175), (184, 119), (175, 119), (175, 62), (65, 62), (65, 119)])
        case .sailboat:
            polygon([(62, 88), (184, 88), (159, 62), (83, 62)])
            polygon([(120, 165), (120, 95), (64, 95)])
            polygon([(128, 155), (171, 95), (128, 95)])
        case .tree:
            polygon([(120, 183), (166, 112), (151, 112), (181, 84), (130, 84), (130, 58), (110, 58), (110, 84), (60, 84), (89, 112), (74, 112)])
        }
        let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
