"""Exercise and benchmark scrollable-embed with generated images and local GGUFs."""
import argparse
import base64
import json
import math
from pathlib import Path
import select
import statistics
import struct
import subprocess
import tempfile
import time
import zlib


def image(width, height, pixel):
    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))

    rows = bytearray()
    for y in range(height):
        rows.append(0)
        for x in range(width):
            rows.extend(pixel(x, y))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def poster(x, y, offset=0):
    if (x - 148 - offset) ** 2 + (y - 147) ** 2 < 81 ** 2:
        return (22, 73, 113)
    if 146 + offset <= x < 302 + offset and 146 <= y < 216:
        return (190, 58, 29)
    return (242, 230, 197)


def jpeg_fixture():
    with tempfile.TemporaryDirectory() as folder:
        png = Path(folder) / "poster.png"
        jpg = Path(folder) / "poster.jpg"
        png.write_bytes(image(384, 288, lambda x, y: poster(x, y, 4)))
        subprocess.run(
            ["/usr/bin/sips", "-s", "format", "jpeg", str(png), "--out", str(jpg)],
            check=True, stdout=subprocess.DEVNULL,
        )
        return jpg.read_bytes()


def encode(data):
    return base64.b64encode(data).decode("ascii")


def cosine(first, second):
    return sum(x * y for x, y in zip(first, second))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper")
    parser.add_argument("main_gguf")
    parser.add_argument("mmproj_gguf")
    args = parser.parse_args()

    fixtures = [
        encode(image(384, 288, poster)),
        encode(jpeg_fixture()),
        encode(image(384, 288, lambda x, y:
                     (245, 222, 23) if (x // 32 + y // 32) % 2 else (80, 28, 147))),
    ]
    samples = (fixtures * 3)[:8]
    oversized_dimension = encode(image(4_097, 1, lambda x, y: (0, 0, 0)))

    began = time.monotonic()
    with subprocess.Popen(
        [args.helper, args.main_gguf, args.mmproj_gguf],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    ) as child:
        def receive():
            if not select.select([child.stdout], [], [], 60)[0]:
                raise TimeoutError("No response from scrollable-embed within 60 seconds.")
            line = child.stdout.readline()
            if not line:
                raise EOFError("scrollable-embed closed stdout.")
            return json.loads(line)

        def send(data):
            child.stdin.write(data + b"\n")
            child.stdin.flush()
            return receive()

        def infer(images):
            response = send(json.dumps({"images": images}).encode())
            vectors = response["embeddings"]
            assert len(vectors) == len(images), response.keys()
            for vector in vectors:
                assert len(vector) == 768
                assert all(math.isfinite(number) for number in vector)
                assert abs(cosine(vector, vector) - 1) < 1e-5
            return vectors

        try:
            assert receive() == {"ready": True, "dimensions": 768}
            startup = time.monotonic() - began

            began = time.monotonic()
            first = infer(fixtures[:1])[0]
            cold_inference = time.monotonic() - began

            assert "error" in send(b"not JSON")
            assert "error" in send(b'{"images":[]}')
            assert "error" in send(b'{"images":["invalid"]}')
            assert "error" in send(json.dumps({"images": ["x"] * 9}).encode())
            assert "error" in send(json.dumps({"images": [oversized_dimension]}).encode())
            assert "24 MiB" in send(b"x" * (24 * 1024 * 1024 + 1))["error"]

            singles = []
            batches = []
            for _ in range(5):
                began = time.monotonic()
                assert cosine(infer(fixtures[:1])[0], first) > 0.99999
                singles.append(time.monotonic() - began)

                began = time.monotonic()
                vectors = infer(samples)
                batches.append(time.monotonic() - began)
                assert cosine(vectors[0], first) > 0.99999
                for i in range(3, len(vectors)):
                    assert cosine(vectors[i], vectors[i % 3]) > 0.99999

            near = cosine(vectors[0], vectors[1])
            different = cosine(vectors[0], vectors[2])
            assert near > different + 0.1, (near, different)
            print(json.dumps({
                "startup_ms": round(startup * 1000, 1),
                "first_image_ms": round(cold_inference * 1000, 1),
                "warm_single_median_ms": round(statistics.median(singles) * 1000, 1),
                "warm_eight_median_ms": round(statistics.median(batches) * 1000, 1),
                "warm_eight_images_per_second": round(8 / statistics.median(batches), 1),
                "near_cosine": round(near, 4),
                "different_cosine": round(different, 4),
            }, indent=2))

            child.stdin.close()
            assert child.wait(timeout=5) == 0
        except BaseException:
            child.kill()
            raise


if __name__ == "__main__":
    main()
