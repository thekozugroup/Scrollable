import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

@main
struct ImagePreviewFixtures {
    static func main() throws {
        let helper = URL(fileURLWithPath: CommandLine.arguments[1])
        func run(_ data: Data, arguments: [String]) throws -> (Int32, Data) {
            let process = Process(), input = Pipe(), output = Pipe()
            process.executableURL = helper; process.arguments = arguments
            process.standardInput = input; process.standardOutput = output; process.standardError = Pipe()
            try process.run()
            let writer = Thread {
                try? input.fileHandleForWriting.write(contentsOf: data)
                try? input.fileHandleForWriting.close()
            }
            writer.start()
            let bytes = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, bytes)
        }
        let context = CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        let source = NSMutableData()
        let destination = CGImageDestinationCreateWithData(source, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        let (status, output) = try run(source as Data, arguments: ["128"])
        precondition(status == 0)
        precondition(output.starts(with: [0xff, 0xd8, 0xff]))
        let decoded = CGImageSourceCreateWithData(output as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(decoded, 0, nil)!
        precondition(image.width == 64 && image.height == 128)
        let (smallStatus, smallOutput) = try run(source as Data, arguments: ["1000"])
        precondition(smallStatus == 0)
        let smallSource = CGImageSourceCreateWithData(smallOutput as CFData, nil)!
        let smallImage = CGImageSourceCreateImageAtIndex(smallSource, 0, nil)!
        precondition(smallImage.width == 200 && smallImage.height == 400)
        let (pngStatus, pngOutput) = try run(source as Data, arguments: ["128", "--png"])
        precondition(pngStatus == 0 && pngOutput.starts(with: [0x89, 0x50, 0x4e, 0x47]))
        let pdfData = NSMutableData()
        let pdfConsumer = CGDataConsumer(data: pdfData as CFMutableData)!
        var pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let pdf = CGContext(consumer: pdfConsumer, mediaBox: &pageBounds, nil)!
        pdf.beginPDFPage(nil); pdf.setFillColor(CGColor(gray: 0.2, alpha: 1)); pdf.fill(pageBounds); pdf.endPDFPage(); pdf.closePDF()
        let (pdfStatus, pdfOutput) = try run(pdfData as Data, arguments: ["128"])
        precondition(pdfStatus == 0 && pdfOutput.starts(with: [0x89, 0x50, 0x4e, 0x47]))
        let pdfImage = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(pdfOutput as CFData, nil)!, 0, nil)!
        precondition(pdfImage.width == 99 && pdfImage.height == 128)
        let invalid = try run(Data("invalid".utf8), arguments: ["128"])
        precondition(invalid.0 != 0)
        let invalidSize = try run(source as Data, arguments: ["4097"])
        precondition(invalidSize.0 != 0)
        let oversized = try run(Data(repeating: 0, count: 64 * 1024 * 1024 + 1), arguments: ["128"])
        precondition(oversized.0 != 0)

        let label = "Native Drop"
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        context.textPosition = CGPoint(x: 24, y: 76)
        let text = NSAttributedString(string: label, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 52, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ])
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        let fixture = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let imageFile = CGImageDestinationCreateWithURL(fixture as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(imageFile, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(imageFile))
        let (ocrStatus, ocrOutput) = try run(Data(), arguments: ["--extract-text", "image", fixture.path, "3000"])
        precondition(ocrStatus == 0 && String(decoding: ocrOutput, as: UTF8.self).contains(label))
        print("image preview orientation, aspect, limits, malformed input and OCR passed")
    }
}
