"""Independent checks for synthetic, opaque, marks-only fixtures. See QA/README.md."""

import argparse
import io
import struct
import unittest
import zlib

from PIL import Image, PngImagePlugin
import pymupdf


def pixels(png):
    """Reject alternate content and compare unpremultiplied samples, including alpha."""
    offset = 8
    while True:
        if offset + 12 > len(png):
            raise ValueError("Missing PNG terminator")
        length, tag = struct.unpack_from(">I4s", png, offset)
        end = offset + length + 12
        if end > len(png) or tag not in {
            b"IHDR", b"IDAT", b"IEND", b"sRGB", b"cHRM", b"gAMA", b"pHYs", b"iCCP"
        }:
            raise ValueError("Unexpected PNG chunk")
        if zlib.crc32(png[offset+4:end-4]) != int.from_bytes(png[end-4:end], "big"):
            raise ValueError("Bad PNG checksum")
        offset = end
        if tag == b"IEND":
            if length or end != len(png):
                raise ValueError("Trailing PNG content")
            break
    with Image.open(io.BytesIO(png), formats=["PNG"]) as image:
        return image.convert("RGBA")


def compare(image, expected):
    if image.size != expected.size or image.tobytes() != expected.tobytes():
        raise ValueError("Unexpected source pixels")


def check_pdf(data, expected, forbidden):
    """Inspect source objects even if a later drawing operation hides the leak."""
    with pymupdf.open(stream=data, filetype="pdf") as doc:
        if doc.embfile_count() or doc.get_ocgs() or doc.version_count != 1:
            raise ValueError("Extra document content")
        images = []
        for xref in range(1, doc.xref_length()):
            if doc.xref_get_key(xref, "Subtype")[1] == "/Image":
                images.append(xref)
                if len(images) > len(expected):
                    raise ValueError("Unexpected embedded image")
            if forbidden and doc.xref_is_stream(xref) and forbidden.encode() in doc.xref_stream(xref):
                raise ValueError("Forbidden text")
        placed = []
        for page in doc:
            if page.first_annot or page.get_links() or (forbidden and forbidden in page.get_text()):
                raise ValueError("Unexpected annotations or text")
            placed.extend(info["xref"] for info in page.get_image_info(xrefs=True))
        if len(placed) != len(expected) or set(images) != set(placed):
            raise ValueError("Missing, hidden or extra images")
        for ref, wanted in zip(placed, expected):
            sample = pymupdf.Pixmap(doc, ref)
            if sample.n != 3 or sample.alpha:
                raise ValueError("Expected a plain RGB fixture")
            actual = Image.frombytes("RGB", (sample.width, sample.height), sample.samples)
            compare(actual.convert("RGBA"), wanted)


def encode(image, **options):
    buffer = io.BytesIO()
    image.save(buffer, format="PNG", **options)
    return buffer.getvalue()


class Controls(unittest.TestCase):
    def setUp(self):
        self.expected = Image.new("RGBA", (641, 389), "white")
        self.expected.paste("black", (300, 120, 380, 180))

    def test_samples(self):
        compare(pixels(encode(self.expected)), self.expected)
        for alpha in (255, 0):
            expected = self.expected.copy()
            expected.putpixel((379, 179), (0, 0, 0, alpha))
            compare(pixels(encode(expected)), expected)
            poisoned = expected.copy()
            poisoned.putpixel((379, 179), (255, 0, 0, alpha))
            with self.assertRaisesRegex(ValueError, "Unexpected source pixels"):
                compare(pixels(encode(poisoned)), expected)
        with self.assertRaises(ValueError):
            compare(pixels(encode(Image.new("RGBA", self.expected.size, "black"))), self.expected)

    def test_metadata(self):
        info = PngImagePlugin.PngInfo()
        info.add_text("Comment", "removed-note")
        with self.assertRaisesRegex(ValueError, "Unexpected PNG chunk"):
            pixels(encode(self.expected, pnginfo=info))
        with self.assertRaisesRegex(ValueError, "Trailing"):
            pixels(encode(self.expected) + b"original")

    def test_embedded_image_under_cover(self):
        for defect in ["none", "source", "note"]:
            with pymupdf.open() as doc:
                page = doc.new_page(width=641, height=389)
                image = self.expected.convert("RGB")
                if defect == "source":
                    image.putpixel((354, 135), (255, 0, 0))
                page.insert_image(page.rect, stream=encode(image))
                page.draw_rect((300, 120, 380, 180), fill=(0, 0, 0))
                if defect == "note":
                    page.insert_text((20, 20), "removed-note")
                data = doc.tobytes()
            if defect == "none":
                check_pdf(data, [self.expected], "removed-note")
            else:
                with self.assertRaisesRegex(ValueError, "source pixels|text"):
                    check_pdf(data, [self.expected], "removed-note")


if __name__ == "__main__":
    from pathlib import Path

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("reference", type=Path, nargs="+")
    parser.add_argument("--forbidden", default="")
    args = parser.parse_args()
    references = [pixels(path.read_bytes()) for path in args.reference]
    if args.artifact.suffix.lower() == ".pdf":
        check_pdf(args.artifact.read_bytes(), references, args.forbidden)
    elif len(references) == 1:
        compare(pixels(args.artifact.read_bytes()), references[0])
    else:
        parser.error("PNG needs exactly one reference")
    print("Matched synthetic fixture")
