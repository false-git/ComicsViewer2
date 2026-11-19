import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Darwin
import ZIPFoundation

@main
struct ArchiveBenchmark {
    static func main() async {
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--open") {
            guard arguments.indices.contains(index + 1) else {
                print("usage: ComicsViewer2Bench --open <archive>")
                exit(2)
            }
            await openArchive(path: arguments[index + 1])
            return
        }

        guard arguments.contains("--spike") || arguments.contains("--image") else {
            print("usage: ComicsViewer2Bench --spike | --image | --open <archive>")
            return
        }

        if arguments.contains("--image") {
            do {
                let jpeg = try makeSizedJPEG()
                print("jpeg.size=\(bytes(UInt64(jpeg.count)))")
                if let dimensions = imageDimensions(jpeg) {
                    print("jpeg.dimensions=\(dimensions.width)x\(dimensions.height)")
                }
            } catch {
                fputs("FATAL: \(describe(error))\n", stderr)
                exit(1)
            }
            return
        }

        let root = URL(fileURLWithPath: "/tmp/comicsviewer2-m1-2-\(getpid())", isDirectory: true)
        do {
            try? FileManager.default.removeItem(at: root)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }

            printEnvironment()
            try runNameEncodingSpike(root: root)
            try runNestedSpike(root: root)
            try runZIP64AndEntryCountSpike(root: root)
            try runPerformanceSpike(root: root)
            try runFailureSpike(root: root)
            print("\nSPIKE COMPLETE")
        } catch {
            fputs("FATAL: \(describe(error))\n", stderr)
            exit(1)
        }
    }

    private static func openArchive(path: String) async {
        do {
            let session = try ArchiveSession(url: URL(fileURLWithPath: path))
            let book = await session.book
            print("archive.name=\(book.archiveName)")
            print("archive.pages=\(book.pageCount)")
            for page in book.pages {
                print("page.\(page.pageNumber)=\(page.displayPath)")
            }
        } catch {
            print("OPEN_ERROR=\(describe(error))")
            exit(1)
        }
    }
}

// MARK: - Environment

private func printEnvironment() {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    let os = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    #if arch(arm64)
    let arch = "arm64"
    #elseif arch(x86_64)
    let arch = "x86_64"
    #else
    let arch = "unknown"
    #endif
    print("== Environment ==")
    print("date=\(ISO8601DateFormatter().string(from: Date()))")
    print("macOS=\(os)")
    print("arch=\(arch)")
    print("swift=6 language mode (compiled with Xcode 27.2 toolchain)")
    print("ZIPFoundation=0.9.20")
    print("fixtures=/tmp (temporary; deleted after run)")
    print("")
}

private func describe(_ error: Error) -> String {
    "\(String(reflecting: type(of: error))): \(String(describing: error))"
}

private func measure(runs: Int = 5, _ body: () throws -> Void) rethrows -> Timing {
    let clock = ContinuousClock()
    var samples: [Double] = []
    for _ in 0..<runs {
        let start = clock.now
        try body()
        let elapsed = start.duration(to: clock.now)
        samples.append(seconds(elapsed))
    }
    return Timing(samples: samples)
}

private func seconds(_ duration: Duration) -> Double {
    let components = duration.components
    return Double(components.seconds) + Double(components.attoseconds) / 1e18
}

private func millis(_ value: Double) -> String {
    String(format: "%.3f ms", value * 1000)
}

private func bytes(_ value: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .file)
}

private func residentMemoryBytes() -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    guard result == KERN_SUCCESS else { return 0 }
    return UInt64(info.resident_size)
}

private struct Timing {
    let samples: [Double]

    var median: Double {
        let sorted = samples.sorted()
        return sorted[sorted.count / 2]
    }

    var p95: Double {
        let sorted = samples.sorted()
        let index = max(0, min(sorted.count - 1, Int(ceil(Double(sorted.count) * 0.95)) - 1))
        return sorted[index]
    }

    var summary: String {
        let sorted = samples.sorted()
        return "median=\(millis(median)) p95=\(millis(p95)) min=\(millis(sorted.first ?? 0)) max=\(millis(sorted.last ?? 0))"
    }
}

// MARK: - (a) Entry names

private func runNameEncodingSpike(root: URL) throws {
    print("== (a) Entry name encoding ==")

    let cp932Name = "ページ1.jpg"
    guard let cp932Bytes = cp932Name.data(using: .shiftJIS) else {
        print("cp932_encode=FAILED")
        return
    }
    let cp932URL = root.appendingPathComponent("cp932.zip")
    let cp932Data = Data("hello".utf8)
    let cp932Zip = try RawZipWriter.makeZip(entries: [
        RawEntry(nameBytes: cp932Bytes, data: cp932Data, flags: 0, method: 0)
    ])
    try cp932Zip.write(to: cp932URL)

    print("cp932_raw_bytes=\(cp932Bytes.count) bytes")
    print("cp932_local_header_flag=\(try RawZipWriter.firstLocalHeaderFlags(in: cp932Zip) ?? 0)")

    let cp932Archive = try Archive(url: cp932URL, accessMode: .read)
    let cp932Entries = Array(cp932Archive)
    print("cp932_entries=\(cp932Entries.count)")
    if let entry = cp932Entries.first {
        print("cp932_entry.path=\(quoted(entry.path))")
        print("cp932_entry.path(using:.shiftJIS)=\(quoted(entry.path(using: .shiftJIS)))")
        print("cp932_entry.path(using:.utf8)=\(quoted(entry.path(using: .utf8)))")
        let extracted = try extractData(cp932Archive, entry)
        print("cp932_extract=\(extracted == cp932Data ? "ok" : "mismatch")")
    }

    let cp932ArchiveWithEncoding = try Archive(url: cp932URL, accessMode: .read, pathEncoding: .shiftJIS)
    if let entry = cp932ArchiveWithEncoding[cp932Name] {
        print("cp932_subscript_pathEncoding=ok")
        print("cp932_subscript_extract=\(try extractData(cp932ArchiveWithEncoding, entry) == cp932Data ? "ok" : "mismatch")")
    } else {
        print("cp932_subscript_pathEncoding=not found")
    }

    let utf8URL = root.appendingPathComponent("utf8.zip")
    let utf8Zip = try makeZipFoundationArchive(at: utf8URL, entries: [
        ("ページ1.jpg", Data("hello".utf8), CompressionMethod.none)
    ])
    print("utf8_write_size=\(bytes(UInt64(utf8Zip)))")
    let utf8Archive = try Archive(url: utf8URL, accessMode: .read)
    if let entry = Array(utf8Archive).first {
        print("utf8_entry.path=\(quoted(entry.path))")
        print("utf8_entry.path(using:.utf8)=\(quoted(entry.path(using: .utf8)))")
        print("utf8_entry.path(using:.shiftJIS)=\(quoted(entry.path(using: .shiftJIS)))")
        print("utf8_local_header_flag=\(try RawZipWriter.firstLocalHeaderFlags(in: Data(contentsOf: utf8URL)) ?? 0)")
    }

    let writerURL = root.appendingPathComponent("writer-encoding.zip")
    _ = try makeZipFoundationArchive(
        at: writerURL,
        entries: [(cp932Name, Data("hello".utf8), CompressionMethod.none)],
        pathEncoding: .shiftJIS
    )
    let writerData = try Data(contentsOf: writerURL)
    let writerFlag = try RawZipWriter.firstLocalHeaderFlags(in: writerData) ?? 0
    print("zipfoundation_write_with_pathEncoding.shiftJIS_flag=\(writerFlag)")
    print("zipfoundation_write_utf8_bit=\((writerFlag & 0x0800) != 0)")

    print("recommended_decode=utf8 if path(using:.utf8) is non-empty, otherwise shiftJIS")
    print("")
}

private func quoted(_ value: String) -> String {
    "\"\(value)\""
}

// MARK: - (b) Nested archives

private func runNestedSpike(root: URL) throws {
    print("== (b) Nested archive in memory ==")
    let pageData = try makeJPEG(width: 64, height: 96, quality: 0.8)
    print("nested_page_jpeg=\(bytes(UInt64(pageData.count)))")

    var payload = pageData
    var levelURL = root.appendingPathComponent("nested-level4.zip")
    _ = try makeZipFoundationArchive(at: levelURL, entries: [("page.jpg", payload, CompressionMethod.none)])
    var levelSize = try fileSize(levelURL)
    print("level4_size=\(bytes(levelSize))")

    for level in stride(from: 3, through: 1, by: -1) {
        let sourceURL = levelURL
        let nextURL = root.appendingPathComponent("nested-level\(level).zip")
        payload = try Data(contentsOf: sourceURL)
        _ = try makeZipFoundationArchive(
            at: nextURL,
            entries: [("nested-level\(level + 1).zip", payload, CompressionMethod.none)]
        )
        levelURL = nextURL
        levelSize = try fileSize(levelURL)
        print("level\(level)_size=\(bytes(levelSize))")
    }

    let topData = try Data(contentsOf: levelURL)
    let topArchive = try Archive(data: topData, accessMode: .read)
    let result = try walkNested(archive: topArchive, prefix: "", depth: 1)

    print("nested_depth_reached=\(result.depth)")
    print("nested_paths=\(result.paths.joined(separator: ","))")
    print("nested_page_bytes=\(result.pageBytes == pageData ? "ok" : "mismatch")")
    print("")
}

private struct NestedWalkResult {
    var depth: Int
    var paths: [String]
    var pageBytes: Data?
}

private func walkNested(archive: Archive, prefix: String, depth: Int) throws -> NestedWalkResult {
    var maxDepth = depth
    var paths: [String] = []
    var pageBytes: Data?

    for entry in archive {
        let name = decodedName(entry)
        let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
        if entry.type == .directory {
            continue
        }
        if name.lowercased().hasSuffix(".zip") {
            let data = try extractData(archive, entry)
            let subArchive = try Archive(data: data, accessMode: .read)
            let sub = try walkNested(archive: subArchive, prefix: path, depth: depth + 1)
            maxDepth = max(maxDepth, sub.depth)
            paths.append(contentsOf: sub.paths)
            if let bytes = sub.pageBytes {
                pageBytes = bytes
            }
        } else {
            paths.append(path)
            if name.lowercased().hasSuffix(".jpg") {
                pageBytes = try extractData(archive, entry)
            }
        }
    }

    return NestedWalkResult(depth: maxDepth, paths: paths, pageBytes: pageBytes)
}

// MARK: - (c) ZIP64 and many entries

private func runZIP64AndEntryCountSpike(root: URL) throws {
    print("== (c) ZIP64 and many entries ==")

    let zip64URL = root.appendingPathComponent("small-zip64.zip")
    let zip64Data = Data("hello".utf8)
    let zip64Zip = try RawZipWriter.makeZip(
        entries: [
            RawEntry(nameBytes: Data("zip64.txt".utf8), data: zip64Data, flags: 0, method: 0, zip64Sizes: true)
        ],
        forceZIP64: true
    )
    try zip64Zip.write(to: zip64URL)
    let zip64Signatures = try RawZipWriter.signatures(in: zip64Zip)
    print("small_zip64.eocd64=\(zip64Signatures.hasEOCD64)")
    print("small_zip64.locator=\(zip64Signatures.hasLocator)")
    print("small_zip64.extra_field=\(zip64Signatures.hasZIP64ExtraField)")
    let zip64Archive = try Archive(url: zip64URL, accessMode: .read)
    if let entry = Array(zip64Archive).first {
        print("small_zip64.entry=\(quoted(decodedName(entry)))")
        print("small_zip64.uncompressedSize=\(entry.uncompressedSize)")
        print("small_zip64.extract=\(try extractData(zip64Archive, entry) == zip64Data ? "ok" : "mismatch")")
    } else {
        print("small_zip64.entry=not found")
    }
    print("small_zip64.size=\(bytes(try fileSize(zip64URL)))")

    let manyURL = root.appendingPathComponent("many-entries.zip")
    let entryCount = 70_000
    var entries: [RawEntry] = []
    entries.reserveCapacity(entryCount)
    for index in 0..<entryCount {
        let name = String(format: "entry_%05d.txt", index)
        entries.append(RawEntry(nameBytes: Data(name.utf8), data: Data(), flags: 0, method: 0))
    }
    let creationStart = ContinuousClock.now
    let manyZip = try RawZipWriter.makeZip(entries: entries, forceZIP64: true)
    let creationElapsed = seconds(creationStart.duration(to: ContinuousClock.now))
    try manyZip.write(to: manyURL)
    let manySize = try fileSize(manyURL)
    let manySignatures = try RawZipWriter.signatures(in: manyZip)
    print("many.entries=\(entryCount)")
    print("many.size=\(bytes(manySize))")
    print("many.creation=\(millis(creationElapsed))")
    print("many.eocd64=\(manySignatures.hasEOCD64)")
    print("many.locator=\(manySignatures.hasLocator)")
    print("many.extra_field=\(manySignatures.hasZIP64ExtraField)")

    let manyBefore = residentMemoryBytes()
    let manyWarmup = {
        let archive = try Archive(url: manyURL, accessMode: .read)
        var count = 0
        for entry in archive {
            _ = decodedName(entry)
            count += 1
        }
        if count != entryCount {
            throw BenchError.unexpectedCount(expected: entryCount, actual: count)
        }
    }
    try manyWarmup()
    let timing = try measure(runs: 5) {
        try manyWarmup()
    }
    let manyAfter = residentMemoryBytes()
    print("many.open_and_list.\(timing.summary)")
    print("many.resident_delta=\(bytes(manyAfter > manyBefore ? manyAfter - manyBefore : 0))")

    try FileManager.default.removeItem(at: manyURL)
    try FileManager.default.removeItem(at: zip64URL)
    print("")
}

// MARK: - (d) Performance

private func runPerformanceSpike(root: URL) throws {
    print("== (d) 200 MB / 100 pages ==")
    let jpegStart = ContinuousClock.now
    let jpeg = try makeSizedJPEG()
    let jpegElapsed = seconds(jpegStart.duration(to: ContinuousClock.now))
    print("jpeg.size=\(bytes(UInt64(jpeg.count)))")
    print("jpeg.creation=\(millis(jpegElapsed))")

    let archiveURL = root.appendingPathComponent("performance-100-pages.zip")
    let pageCount = 100
    let archiveStart = ContinuousClock.now
    let archive = try Archive(url: archiveURL, accessMode: .create)
    for index in 0..<pageCount {
        let name = String(format: "page_%03d.jpg", index)
        try archive.addEntry(
            with: name,
            type: .file,
            uncompressedSize: Int64(jpeg.count),
            compressionMethod: .deflate
        ) { position, size in
            let start = Int(position)
            let end = min(start + size, jpeg.count)
            guard start <= end else { return Data() }
            return jpeg.subdata(in: start..<end)
        }
    }
    let archiveElapsed = seconds(archiveStart.duration(to: ContinuousClock.now))
    let archiveSize = try fileSize(archiveURL)
    print("archive.pages=\(pageCount)")
    print("archive.size=\(bytes(archiveSize))")
    print("archive.creation=\(millis(archiveElapsed))")

    let before = residentMemoryBytes()
    var listedCount = 0
    let listOnce = {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        var count = 0
        for entry in archive {
            _ = decodedName(entry)
            count += 1
        }
        listedCount = count
    }
    try listOnce()
    let listTiming = try measure(runs: 5) {
        try listOnce()
    }
    let afterList = residentMemoryBytes()
    print("list.entries=\(listedCount)")
    print("list.\(listTiming.summary)")
    print("list.resident_delta=\(bytes(afterList > before ? afterList - before : 0))")

    let firstEntry: Entry? = try {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        return Array(archive).first(where: { $0.type == .file })
    }()
    guard let firstEntry else { throw BenchError.missingEntry }

    let extractOnce = {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        _ = try extractData(archive, firstEntry)
    }
    try extractOnce()
    let extractTiming = try measure(runs: 5) {
        try extractOnce()
    }
    let afterExtract = residentMemoryBytes()
    print("extract_first.\(extractTiming.summary)")
    print("extract_first.resident_delta=\(bytes(afterExtract > afterList ? afterExtract - afterList : 0))")

    let fullData = try {
        let archive = try Archive(url: archiveURL, accessMode: .read)
        return try extractData(archive, firstEntry)
    }()
    print("extract_first.bytes=\(bytes(UInt64(fullData.count)))")
    print("extract_first.matches_jpeg=\(fullData == jpeg)")

    _ = try decodeJPEG(fullData)
    let decodeTiming = try measure(runs: 5) {
        _ = try decodeJPEG(fullData)
    }
    let afterDecode = residentMemoryBytes()
    print("decode_first.\(decodeTiming.summary)")
    if let dimensions = imageDimensions(fullData) {
        print("decode_first.source_dimensions=\(dimensions.width)x\(dimensions.height)")
    }
    print("decode_first.resident_delta=\(bytes(afterDecode > afterExtract ? afterDecode - afterExtract : 0))")

    for limit in [4_096, 16_384, 65_536, 262_144] {
        let prefix = try extractPrefix(archiveURL: archiveURL, entry: firstEntry, limit: limit)
        let properties = imageDimensions(prefix)
        if let properties {
            print("prefix.\(limit).bytes=\(prefix.count) dimensions=\(properties.width)x\(properties.height)")
        } else {
            print("prefix.\(limit).bytes=\(prefix.count) dimensions=unavailable")
        }
    }

    try FileManager.default.removeItem(at: archiveURL)
    print("")
}

// MARK: - (e) Failure modes and partial reads

private func runFailureSpike(root: URL) throws {
    print("== (e) Failure modes ==")

    let validData = Data("hello".utf8)
    let validZip = try RawZipWriter.makeZip(entries: [
        RawEntry(nameBytes: Data("hello.txt".utf8), data: validData, flags: 0, method: 0)
    ])
    let validURL = root.appendingPathComponent("valid.zip")
    try validZip.write(to: validURL)

    let truncatedURL = root.appendingPathComponent("truncated.zip")
    try Data(validZip.prefix(validZip.count / 2)).write(to: truncatedURL)
    do {
        _ = try Archive(url: truncatedURL, accessMode: .read)
        print("truncated=opened unexpectedly")
    } catch {
        print("truncated=\(describe(error))")
    }

    let crcURL = root.appendingPathComponent("crc-error.zip")
    var crcBroken = validZip
    let dataOffset = 30 + "hello.txt".utf8.count
    crcBroken[crcBroken.startIndex + dataOffset] ^= 0xFF
    try crcBroken.write(to: crcURL)
    do {
        let archive = try Archive(url: crcURL, accessMode: .read)
        if let entry = Array(archive).first {
            let (_, checksum) = try extractDataWithChecksum(archive, entry)
            print("crc_error=no throw")
            print("crc_error.checksum_match=\(checksum == entry.checksum)")
            print("crc_error.expected=\(String(format: "0x%08X", entry.checksum))")
            print("crc_error.actual=\(String(format: "0x%08X", checksum))")
        } else {
            print("crc_error=no entry")
        }
    } catch {
        print("crc_error=\(describe(error))")
    }

    let encryptedURL = root.appendingPathComponent("encrypted.zip")
    let encryptedData = Data([0x01, 0x02, 0x03, 0x04])
    let encryptedZip = try RawZipWriter.makeZip(entries: [
        RawEntry(
            nameBytes: Data("secret.txt".utf8),
            data: encryptedData,
            flags: 0x0001,
            method: 0,
            crcOverride: crc32(validData)
        ),
        RawEntry(nameBytes: Data("after-secret.txt".utf8), data: validData, flags: 0, method: 0)
    ])
    try encryptedZip.write(to: encryptedURL)
    do {
        let archive = try Archive(url: encryptedURL, accessMode: .read)
        let names = Array(archive).map(decodedName)
        print("encrypted=no throw")
        print("encrypted.iterated_entries=\(names.count)")
        print("encrypted.names=\(names.joined(separator: ","))")
        print("encrypted.entry_after_encrypted_visible=\(names.contains("after-secret.txt"))")
    } catch {
        print("encrypted=\(describe(error))")
    }

    let unsupportedURL = root.appendingPathComponent("unsupported-compression.zip")
    let unsupportedZip = try RawZipWriter.makeZip(entries: [
        RawEntry(nameBytes: Data("bzip2.txt".utf8), data: validData, flags: 0, method: 12)
    ])
    try unsupportedZip.write(to: unsupportedURL)
    do {
        let archive = try Archive(url: unsupportedURL, accessMode: .read)
        if let entry = Array(archive).first {
            _ = try extractData(archive, entry)
            print("unsupported_compression=extract succeeded unexpectedly")
        } else {
            print("unsupported_compression=no entry")
        }
    } catch {
        print("unsupported_compression=\(describe(error))")
    }

    print("partial_read=covered by (d) prefix results")
    print("")
}

// MARK: - ZIPFoundation helpers

private func makeZipFoundationArchive(
    at url: URL,
    entries: [(String, Data, CompressionMethod)],
    pathEncoding: String.Encoding? = nil
) throws -> Int {
    let archive = try Archive(url: url, accessMode: .create, pathEncoding: pathEncoding)
    for (name, data, compression) in entries {
        try archive.addEntry(
            with: name,
            type: .file,
            uncompressedSize: Int64(data.count),
            compressionMethod: compression
        ) { position, size in
            let start = Int(position)
            let end = min(start + size, data.count)
            guard start <= end else { return Data() }
            return data.subdata(in: start..<end)
        }
    }
    return dataSize(url)
}

private func extractData(_ archive: Archive, _ entry: Entry) throws -> Data {
    try extractDataWithChecksum(archive, entry).0
}

private func extractDataWithChecksum(_ archive: Archive, _ entry: Entry) throws -> (Data, CRC32) {
    var data = Data()
    let checksum = try archive.extract(entry) { chunk in
        data.append(chunk)
    }
    return (data, checksum)
}

private func extractPrefix(archiveURL: URL, entry: Entry, limit: Int) throws -> Data {
    let archive = try Archive(url: archiveURL, accessMode: .read)
    var data = Data()
    do {
        _ = try archive.extract(entry, bufferSize: limit) { chunk in
            data.append(chunk)
            if data.count >= limit {
                throw PrefixReached()
            }
        }
    } catch is PrefixReached {
        // Expected.
    }
    return data.prefix(limit)
}

private func decodedName(_ entry: Entry) -> String {
    let utf8 = entry.path(using: .utf8)
    if !utf8.isEmpty {
        return utf8
    }
    return entry.path(using: .shiftJIS)
}

private func fileSize(_ url: URL) throws -> UInt64 {
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    return (attributes[.size] as? NSNumber)?.uint64Value ?? 0
}

private func dataSize(_ url: URL) -> Int {
    (try? Data(contentsOf: url).count) ?? 0
}

private struct PrefixReached: Error {}

// MARK: - Image helpers

private func makeJPEG(width: Int, height: Int, quality: Double) throws -> Data {
    let bytesPerRow = width * 4
    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw BenchError.imageContext
    }
    if let data = context.data {
        arc4random_buf(data, bytesPerRow * height)
    }
    guard let image = context.makeImage() else {
        throw BenchError.imageContext
    }

    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        output as CFMutableData,
        UTType.jpeg.identifier as CFString,
        1,
        nil
    ) else {
        throw BenchError.imageDestination
    }
    CGImageDestinationAddImage(
        destination,
        image,
        [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
    )
    guard CGImageDestinationFinalize(destination) else {
        throw BenchError.imageDestination
    }
    return output as Data
}

private func makeSizedJPEG() throws -> Data {
    let candidates: [(Int, Int, Double)] = [
        (1_400, 1_900, 0.62),
        (1_300, 1_800, 0.65),
        (1_500, 2_000, 0.58),
        (1_200, 1_700, 0.70)
    ]
    var selected = try makeJPEG(width: 1_400, height: 1_900, quality: 0.62)
    for candidate in candidates {
        selected = try makeJPEG(width: candidate.0, height: candidate.1, quality: candidate.2)
        if selected.count >= 1_800_000 && selected.count <= 2_600_000 {
            break
        }
    }
    return selected
}

private struct ImageDimensions {
    let width: Int
    let height: Int
}

private func imageDimensions(_ data: Data) -> ImageDimensions? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
          let height = properties[kCGImagePropertyPixelHeight] as? NSNumber
    else {
        return nil
    }
    return ImageDimensions(width: width.intValue, height: height.intValue)
}

private func decodeJPEG(_ data: Data) throws -> ImageDimensions {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(
              source,
              0,
              [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 2_048,
                  kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary
          )
    else {
        throw BenchError.imageDecode
    }
    let width = image.width
    let height = image.height
    guard width > 0, height > 0 else {
        throw BenchError.imageDecode
    }
    let bytesPerRow = width * 4
    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else {
        throw BenchError.imageDecode
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return ImageDimensions(width: width, height: height)
}

// MARK: - Raw ZIP writer for fixtures

private struct RawEntry {
    let nameBytes: Data
    let data: Data
    let flags: UInt16
    let method: UInt16
    let zip64Sizes: Bool
    let crcOverride: UInt32?

    init(
        nameBytes: Data,
        data: Data,
        flags: UInt16 = 0,
        method: UInt16 = 0,
        zip64Sizes: Bool = false,
        crcOverride: UInt32? = nil
    ) {
        self.nameBytes = nameBytes
        self.data = data
        self.flags = flags
        self.method = method
        self.zip64Sizes = zip64Sizes
        self.crcOverride = crcOverride
    }
}

private enum RawZipWriter {
    static func makeZip(entries: [RawEntry], forceZIP64: Bool = false) throws -> Data {
        var output = Data()
        output.reserveCapacity(entries.reduce(0) { $0 + 128 + $1.nameBytes.count + $1.data.count })
        var offsets: [UInt32] = []
        offsets.reserveCapacity(entries.count)

        for entry in entries {
            let offset = output.count
            guard offset <= UInt32.max else { throw BenchError.archiveTooLarge }
            offsets.append(UInt32(offset))
            let crc = entry.crcOverride ?? crc32(entry.data)
            let size = UInt64(entry.data.count)
            let zip64 = entry.zip64Sizes
            let versionNeeded: UInt16 = zip64 ? 45 : 20
            let extra = zip64 ? zip64Extra(uncompressed: size, compressed: size) : Data()

            output.appendLE(UInt32(0x04034b50))
            output.appendLE(versionNeeded)
            output.appendLE(entry.flags)
            output.appendLE(entry.method)
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(crc)
            output.appendLE(zip64 ? UInt32.max : UInt32(size))
            output.appendLE(zip64 ? UInt32.max : UInt32(size))
            output.appendLE(UInt16(entry.nameBytes.count))
            output.appendLE(UInt16(extra.count))
            output.append(entry.nameBytes)
            output.append(extra)
            output.append(entry.data)
        }

        let centralStart = output.count
        for (index, entry) in entries.enumerated() {
            let crc = entry.crcOverride ?? crc32(entry.data)
            let size = UInt64(entry.data.count)
            let zip64 = entry.zip64Sizes
            let versionNeeded: UInt16 = zip64 ? 45 : 20
            let extra = zip64 ? zip64Extra(uncompressed: size, compressed: size) : Data()

            output.appendLE(UInt32(0x02014b50))
            output.appendLE(zip64 ? UInt16(45) : UInt16(20))
            output.appendLE(versionNeeded)
            output.appendLE(entry.flags)
            output.appendLE(entry.method)
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(crc)
            output.appendLE(zip64 ? UInt32.max : UInt32(size))
            output.appendLE(zip64 ? UInt32.max : UInt32(size))
            output.appendLE(UInt16(entry.nameBytes.count))
            output.appendLE(UInt16(extra.count))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt32(0))
            output.appendLE(offsets[index])
            output.append(entry.nameBytes)
            output.append(extra)
        }
        let centralSize = output.count - centralStart

        if forceZIP64 || entries.count > Int(UInt16.max) {
            let eocd64Offset = output.count
            output.appendLE(UInt32(0x06064b50))
            output.appendLE(UInt64(44))
            output.appendLE(UInt16(45))
            output.appendLE(UInt16(45))
            output.appendLE(UInt32(0))
            output.appendLE(UInt32(0))
            output.appendLE(UInt64(entries.count))
            output.appendLE(UInt64(entries.count))
            output.appendLE(UInt64(centralSize))
            output.appendLE(UInt64(centralStart))

            output.appendLE(UInt32(0x07064b50))
            output.appendLE(UInt32(0))
            output.appendLE(UInt64(eocd64Offset))
            output.appendLE(UInt32(1))

            output.appendLE(UInt32(0x06054b50))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16.max)
            output.appendLE(UInt16.max)
            output.appendLE(UInt32.max)
            output.appendLE(UInt32.max)
            output.appendLE(UInt16(0))
        } else {
            output.appendLE(UInt32(0x06054b50))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(entries.count))
            output.appendLE(UInt16(entries.count))
            output.appendLE(UInt32(centralSize))
            output.appendLE(UInt32(centralStart))
            output.appendLE(UInt16(0))
        }

        return output
    }

    static func firstLocalHeaderFlags(in data: Data) throws -> UInt16? {
        guard data.count >= 8, readU32(data, 0) == 0x04034b50 else { return nil }
        return readU16(data, 6)
    }

    static func signatures(in data: Data) throws -> Signatures {
        Signatures(
            hasEOCD64: data.containsSignature([0x50, 0x4b, 0x06, 0x06]),
            hasLocator: data.containsSignature([0x50, 0x4b, 0x06, 0x07]),
            hasZIP64ExtraField: data.containsSignature([0x01, 0x00, 0x10, 0x00])
        )
    }

    struct Signatures {
        let hasEOCD64: Bool
        let hasLocator: Bool
        let hasZIP64ExtraField: Bool
    }

    private static func zip64Extra(uncompressed: UInt64, compressed: UInt64) -> Data {
        var data = Data()
        data.appendLE(UInt16(0x0001))
        data.appendLE(UInt16(16))
        data.appendLE(uncompressed)
        data.appendLE(compressed)
        return data
    }

    private static func readU16(_ data: Data, _ offset: Int) -> UInt16 {
        data.withUnsafeBytes {
            UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
        }
    }

    private static func readU32(_ data: Data, _ offset: Int) -> UInt32 {
        data.withUnsafeBytes {
            UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
        }
    }
}

private func crc32(_ data: Data) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in data {
        crc ^= UInt32(byte)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
        }
    }
    return crc ^ 0xFFFF_FFFF
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { buffer in
            append(contentsOf: buffer)
        }
    }

    func containsSignature(_ signature: [UInt8]) -> Bool {
        range(of: Data(signature)) != nil
    }
}

// MARK: - Errors

private enum BenchError: Error {
    case unexpectedCount(expected: Int, actual: Int)
    case missingEntry
    case imageContext
    case imageDestination
    case imageDecode
    case archiveTooLarge
}
