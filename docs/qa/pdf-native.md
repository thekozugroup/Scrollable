# PDF highlight recovery

Both packaged apps used the same synthetic 80-page PDF. Resurf build 144 found the full phrase “Page 71: synthetic anchor passage” once and navigated to page 71. After saving a Highlight, closing the reader and reopening it, the reader started on page 1. Info still identified the highlight by its full text and page 71. Copying the highlight recovered the quoted passage. The original inspector did not navigate when its text was clicked during this check.

In the Scrollable Preview 5 candidate, the Find button focused the Find in PDF field. Return reported one match and the page field changed to 71. Highlight created one annotation. On reopening, the page field showed 1 and Annotations still contained the full phrase. Clicking the saved annotation selected the passage and returned the page field to 71.

A separate fixture links the production controls to a PDFKit PDFView. It checked an 80-match search, next and previous, cancellation, document replacement, page bounds and selection recovery from the Rust store.

Preview 128 adds **Copy Quote** to saved annotations. In a foreground 80-page PDF, the control copied the exact saved string `Page 71: synthetic anchor passage` while the page field remained at 1. Clicking the quote still provides the separate navigation action. The comparison uses the retained Build 144 copy observation above.

## Imported PDF highlights in Preview 134

On the retained Build 144 page 71, PDFKit found the saved quote at `(50, 696.202, 278.1756, 21.204)` points on a 612 × 792 point page. Normalizing from the lower left matched all four saved components. This page has zero rotation and equal crop and media boxes starting at the origin.

Scrollable can resolve a repeated quote using a uniquely matching rectangle on a page with this geometry. It verifies the managed original against the import receipt and opens those same bytes in PDFKit. The fixture picked the intended occurrence on a page with two identical lines. It also rejected an invalid rectangle, a rotated page, an unverified document, and a different valid PDF at the same path. Larger PDFs above 32 MiB and other page geometries use the text-anchor path. Build 144's live behavior for repeated PDF quotes remains open.

## Repeat the fixture

Set `SCRATCH` to a new disposable directory outside the checkout, `CACHE` to a local Swift module cache, and `HELPER` to the candidate's built `scrollable` helper. From the repository root:

```sh
mkdir -p "$SCRATCH"
xcrun swiftc -swift-version 5 -module-cache-path "$CACHE" \
  mac/LibraryModel.swift mac/ContentExtraction.swift mac/LaterNotifications.swift \
  mac/WidgetBridge.swift mac/WidgetSnapshot.swift mac/WidgetSnapshotWriter.swift \
  mac/ReaderAnnotations.swift mac/ReaderAnnotationSurfaces.swift tests/pdf_roundtrip.swift \
  -o "$SCRATCH/pdf-check"
"$SCRATCH/pdf-check" "$HELPER" "$SCRATCH/fixture"
```

The fixture creates its own PDF and vault. Remove only the disposable scratch directory after the test. Do not point it at a real vault.
