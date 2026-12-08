"""Bakes a downloaded .glb (e.g. from Sketchfab) into a game-ready prop model for assets/props/.

It takes one object out of a pack (or the whole file), applies every transform to the vertices, puts the origin at
the bottom centre, scales it uniformly to fit a box in metres and shrinks its textures. The result is one node with
no rotation or scale, as assets/props/README.md asks. Needs Python 3 with numpy and Pillow.

    python tools/bake_prop.py SRC.glb OUT.glb [--node NAME] [--turn DEG] [--fit W H D] [--max-texture PX]

--node    the name of the object to keep, with everything under it (default: the whole file)
--turn    degrees to turn it about the up axis (counter-clockwise seen from above), so its front faces +Z
--fit     the box (metres, Godot axes: width X, height Y, depth Z) the model is scaled to fit inside
--max-texture  textures bigger than this many pixels on a side are scaled down (default 512)
"""

import argparse
import io
import json
import struct

import numpy as np
from PIL import Image

FLOAT = 5126  # glTF component type of float accessors
COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
INDEX_FORMATS = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32}
CROP_GRID = 256  # texture crops snap to 1/256ths of the texture


def read_glb(path):
    """Returns the glTF JSON and the binary chunk of a .glb file."""
    data = open(path, "rb").read()
    json_len = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + json_len])
    bin_start = 20 + json_len
    bin_len = struct.unpack_from("<I", data, bin_start)[0]
    return gltf, data[bin_start + 8:bin_start + 8 + bin_len]


def node_matrix(node):
    """Returns a node's local transform as a 4x4 matrix."""
    if "matrix" in node:
        return np.array(node["matrix"], dtype=np.float64).reshape(4, 4).T  # glTF stores columns first
    t = np.eye(4)
    t[:3, 3] = node.get("translation", [0, 0, 0])
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    r = np.eye(4)
    r[:3, :3] = [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]
    s = np.diag(list(node.get("scale", [1, 1, 1])) + [1])
    return t @ r @ s


def mesh_nodes(gltf, wanted):
    """Returns (mesh index, world matrix) for every mesh at or under the wanted node (or in the whole scene)."""
    found = []

    def walk(index, parent, inside):
        node = gltf["nodes"][index]
        world = parent @ node_matrix(node)
        inside = inside or wanted is None or node.get("name") == wanted
        if inside and "mesh" in node:
            found.append((node["mesh"], world))
        for child in node.get("children", []):
            walk(child, world, inside)

    for root in gltf["scenes"][gltf.get("scene", 0)]["nodes"]:
        walk(root, np.eye(4), False)
    if not found:
        raise SystemExit("no mesh found under node %r" % wanted)
    return found


def read_accessor(gltf, blob, index):
    """Returns an accessor's data as a numpy array (one row per element)."""
    acc = gltf["accessors"][index]
    if "sparse" in acc:
        raise SystemExit("sparse accessors are not supported")
    view = gltf["bufferViews"][acc["bufferView"]]
    width = COMPONENTS[acc["type"]]
    dtype = np.float32 if acc["componentType"] == FLOAT else INDEX_FORMATS[acc["componentType"]]
    item = np.dtype(dtype).itemsize * width
    stride = view.get("byteStride", item)
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    rows = [np.frombuffer(blob, dtype, width, start + i * stride) for i in range(acc["count"])]
    return np.array(rows).reshape(acc["count"], width)


class Writer:
    """Builds the new file's JSON and binary chunk."""

    def __init__(self):
        self.gltf = {"asset": {"version": "2.0", "generator": "tools/bake_prop.py"}, "bufferViews": [],
                     "accessors": [], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": []}
        self.blob = bytearray()

    def view(self, data, target=None):
        while len(self.blob) % 4:
            self.blob.append(0)
        view = {"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.blob += data
        self.gltf["bufferViews"].append(view)
        return len(self.gltf["bufferViews"]) - 1

    def accessor(self, array, kind, indices=False):
        array = np.ascontiguousarray(array)
        acc = {"bufferView": self.view(array.tobytes(), 34963 if indices else 34962),
               "componentType": 5125 if indices else FLOAT, "count": len(array), "type": kind}
        if kind == "VEC3" and not indices:
            acc["min"] = array.min(axis=0).tolist()
            acc["max"] = array.max(axis=0).tolist()
        self.gltf["accessors"].append(acc)
        return len(self.gltf["accessors"]) - 1

    def save(self, path):
        while len(self.blob) % 4:
            self.blob.append(0)
        self.gltf["buffers"] = [{"byteLength": len(self.blob)}]
        for key in ["textures", "images", "samplers", "materials"]:
            if not self.gltf[key]:
                del self.gltf[key]
        text = json.dumps(self.gltf, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        out = struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(self.blob))
        out += struct.pack("<II", len(text), 0x4E4F534A) + text
        out += struct.pack("<II", len(self.blob), 0x004E4942) + bytes(self.blob)
        open(path, "wb").write(out)


def uv_crops(parts):
    """Returns material -> (u0, v0, u1, v1), the part of its textures this model's UVs use, for materials whose
    UVs all stay inside the texture (an atlas: a pack's objects often share one sheet). Others are left whole."""
    boxes = {}
    for attrs, _, material in parts:
        if material is None or "TEXCOORD_0" not in attrs:
            continue
        uv = attrs["TEXCOORD_0"]
        box = [*uv.min(axis=0), *uv.max(axis=0)]
        old = boxes.get(material, box)
        boxes[material] = [min(old[0], box[0]), min(old[1], box[1]), max(old[2], box[2]), max(old[3], box[3])]
    crops = {}
    for material, b in boxes.items():
        if b[0] < 0 or b[1] < 0 or b[2] > 1 or b[3] > 1:
            continue
        # snapped outwards to whole 1/CROP_GRID steps (whole pixels for textures sized in multiples of it),
        # with one step to spare so texture filtering doesn't bleed in from the edge
        low = [max(np.floor(x * CROP_GRID) - 1, 0) / CROP_GRID for x in b[:2]]
        high = [min(np.ceil(x * CROP_GRID) + 1, CROP_GRID) / CROP_GRID for x in b[2:]]
        crops[material] = low + high
    return crops


def copy_materials(gltf, blob, writer, used, max_px, crops):
    """Copies the used materials (with their textures, cropped and shrunk) and returns old index -> new index."""
    textures, images, samplers, materials = {}, {}, {}, {}

    def image(old, crop):
        key = (old, tuple(crop) if crop else None)
        if key not in images:
            src = gltf["images"][old]
            view = gltf["bufferViews"][src["bufferView"]]
            data = blob[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]]
            picture = Image.open(io.BytesIO(data))
            if crop:
                w, h = picture.size
                picture = picture.crop((int(crop[0] * w), int(crop[1] * h), int(np.ceil(crop[2] * w)),
                                        int(np.ceil(crop[3] * h))))
            if max(picture.size) > max_px:
                picture.thumbnail((max_px, max_px), Image.LANCZOS)
            out = io.BytesIO()
            picture.save(out, "PNG", optimize=True)
            writer.gltf["images"].append({"bufferView": writer.view(out.getvalue()), "mimeType": "image/png"})
            images[key] = len(writer.gltf["images"]) - 1
        return images[key]

    def texture(old, crop):
        key = (old, tuple(crop) if crop else None)
        if key not in textures:
            src = dict(gltf["textures"][old])
            src["source"] = image(src["source"], crop)
            if "sampler" in src:
                if src["sampler"] not in samplers:
                    writer.gltf["samplers"].append(gltf["samplers"][src["sampler"]])
                    samplers[src["sampler"]] = len(writer.gltf["samplers"]) - 1
                src["sampler"] = samplers[src["sampler"]]
            writer.gltf["textures"].append(src)
            textures[key] = len(writer.gltf["textures"]) - 1
        return textures[key]

    def remap(value, crop):
        if isinstance(value, dict):
            return {k: (texture(v, crop) if k == "index" else remap(v, crop)) for k, v in value.items()}
        return value

    for old in sorted(used):
        writer.gltf["materials"].append(remap(gltf["materials"][old], crops.get(old)))
        materials[old] = len(writer.gltf["materials"]) - 1
    return materials


def bake(args):
    gltf, blob = read_glb(args.src)
    found = mesh_nodes(gltf, args.node)
    turn = np.eye(4)
    angle = np.radians(args.turn)
    turn[[0, 0, 2, 2], [0, 2, 0, 2]] = [np.cos(angle), np.sin(angle), -np.sin(angle), np.cos(angle)]
    found = [(mesh, turn @ world) for mesh, world in found]

    # every primitive's vertices moved into world space (normals and tangents turned with them)
    parts = []
    for mesh_index, world in found:
        normal_m = np.linalg.inv(world[:3, :3]).T
        mirrored = np.linalg.det(world[:3, :3]) < 0  # a mirroring transform flips the triangles inside out
        for prim in gltf["meshes"][mesh_index]["primitives"]:
            if prim.get("mode", 4) != 4:
                raise SystemExit("only triangle meshes are supported")
            attrs = {name: read_accessor(gltf, blob, acc).astype(np.float64)
                     for name, acc in prim["attributes"].items()}
            pos = attrs["POSITION"]
            attrs["POSITION"] = (world @ np.c_[pos, np.ones(len(pos))].T).T[:, :3]
            if "NORMAL" in attrs:
                n = (normal_m @ attrs["NORMAL"].T).T
                attrs["NORMAL"] = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
            if "TANGENT" in attrs:
                t = (world[:3, :3] @ attrs["TANGENT"][:, :3].T).T
                t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
                w = attrs["TANGENT"][:, 3:] * (-1 if mirrored else 1)
                attrs["TANGENT"] = np.c_[t, w]
            if "indices" in prim:
                idx = read_accessor(gltf, blob, prim["indices"]).astype(np.uint32).reshape(-1, 3)
            else:
                idx = np.arange(len(pos), dtype=np.uint32).reshape(-1, 3)
            if mirrored:
                idx = idx[:, [0, 2, 1]]
            parts.append((attrs, idx, prim.get("material")))

    # bottom centre to the origin, then scaled to fit the box
    allpos = np.vstack([a["POSITION"] for a, _, _ in parts])
    low, high = allpos.min(axis=0), allpos.max(axis=0)
    size = high - low
    base = np.array([(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2])
    scale = 1.0
    if args.fit:
        scale = min(f / s for f, s in zip(args.fit, size) if s > 0)

    writer = Writer()
    crops = uv_crops(parts)
    materials = copy_materials(gltf, blob, writer, {m for _, _, m in parts if m is not None}, args.max_texture, crops)
    prims = []
    for attrs, idx, material in parts:
        attrs["POSITION"] = (attrs["POSITION"] - base) * scale
        if material in crops:
            c = crops[material]
            attrs["TEXCOORD_0"] = (attrs["TEXCOORD_0"] - [c[0], c[1]]) / [c[2] - c[0], c[3] - c[1]]
        out = {"attributes": {name: writer.accessor(data.astype(np.float32), {2: "VEC2", 3: "VEC3", 4: "VEC4"}[data.shape[1]])
                              for name, data in attrs.items()},
               "indices": writer.accessor(idx.reshape(-1), "SCALAR", indices=True)}
        if material is not None:
            out["material"] = materials[material]
        prims.append(out)
    name = args.node or "Model"
    for key in ["extensionsUsed", "extensionsRequired"]:  # material extensions (e.g. KHR_materials_specular)
        if key in gltf:
            writer.gltf[key] = gltf[key]
    writer.gltf["meshes"] = [{"name": name, "primitives": prims}]
    writer.gltf["nodes"] = [{"name": name, "mesh": 0}]
    writer.gltf["scenes"] = [{"nodes": [0]}]
    writer.gltf["scene"] = 0
    writer.save(args.out)
    print("%s: %d triangles, %.3f x %.3f x %.3f m" % (args.out, sum(len(i) for _, i, _ in parts),
                                                       *(size * scale)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("src")
    parser.add_argument("out")
    parser.add_argument("--node")
    parser.add_argument("--turn", type=float, default=0.0)
    parser.add_argument("--fit", nargs=3, type=float, metavar=("W", "H", "D"))
    parser.add_argument("--max-texture", type=int, default=512)
    bake(parser.parse_args())
