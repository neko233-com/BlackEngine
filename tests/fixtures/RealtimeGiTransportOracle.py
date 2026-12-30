"""Independent integer RGB tuple-grid oracle for tiny RealtimeGiTransport sample.
Maintainer fixture only; the Wang runtime does not depend on Python.
"""
import hashlib
import itertools
import json

DIMENSIONS = (7, 5, 5)
POINTS = tuple(itertools.product(range(7), range(5), range(5)))
DIRECTIONS = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))
# Red emitter at (1,2,2), white diffuse wall x=5.
MATERIALS = {(1, 2, 2): ((255, 0, 0), 64)}
MATERIALS.update({(5, y, z): ((255, 255, 255), 0) for y in range(5) for z in range(5)})

def solve():
    previous = dict.fromkeys(POINTS, (0, 0, 0))
    receipt = []
    for bounce in range(2):
        field = {}
        for point in POINTS:
            if point in MATERIALS:
                field[point] = (0, 0, 0)
                continue
            incoming = [0, 0, 0]
            for direction in DIRECTIONS:
                last = point
                for step in range(1, 9):
                    hit = tuple(point[k] + direction[k] * step for k in range(3))
                    if not all(0 <= hit[k] < DIMENSIONS[k] for k in range(3)):
                        break
                    if hit in MATERIALS:
                        rgb, emission = MATERIALS[hit]
                        for k in range(3):
                            emitted = (rgb[k] * emission * 16 + 127) // 255
                            reflected = (min(rgb[k], 239) * previous[last][k] + 127) // 255
                            incoming[k] += min(1048575, emitted + reflected)
                        break
                    last = hit
            field[point] = tuple((v + 3) // 6 for v in incoming)
        previous = field
        pixels = bytes(channel for z in range(5) for x in range(7)
                       for channel in (*[min(255, (q * 255 + 128) // 256) for q in field[x, 2, z]], 255))
        receipt.append({"bounce": bounce + 1, "front": field[3, 2, 2], "behind": field[6, 2, 2],
                        "rgba_bytes": len(pixels), "sha256": hashlib.sha256(pixels).hexdigest()})
    return receipt

if __name__ == "__main__":
    result = solve()
    assert result[0]["front"] == (171, 0, 0) and result[1]["front"] == (224, 0, 0)
    assert all(row["behind"] == (0, 0, 0) and row["rgba_bytes"] == 140 for row in result)
    assert [row["sha256"] for row in result] == [
        "d9e10a522a32e8c30985237513adefbeba4e82a290056a7c6380d59fd1d3092b",
        "806c7296232af4e0699c3f50a3d3690c7681c2db550574f11b4dfc070f62c1c5",
    ]
    print(json.dumps(result, sort_keys=True))
