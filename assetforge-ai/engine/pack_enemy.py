"""repaint.py の結果（面の向きを直した model.glb と paint.png）を 1 つの GLB にまとめる。

python pack_enemy.py model.glb paint.png 出力.glb
塗りの絵を差し替え、画風に使わない凹凸・粗さの絵を外す。形・骨・動きの中身には触らない。
"""
import io
import json
import struct
import sys

from PIL import Image

src, paint, out = sys.argv[1:4]
raw = open(src, "rb").read()
n = struct.unpack("<I", raw[12:16])[0]
doc = json.loads(raw[20:20 + n])
data = raw[28 + n:]
mat = doc["materials"][0]
base = doc["textures"][mat["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
keep = {base}
mat.pop("normalTexture", None)
mat.pop("occlusionTexture", None)
mat["pbrMetallicRoughness"].pop("metallicRoughnessTexture", None)
mat["pbrMetallicRoughness"].update(metallicFactor=0, roughnessFactor=1)
if "emissiveTexture" in mat:
    keep.add(doc["textures"][mat["emissiveTexture"]["index"]]["source"])
buf = io.BytesIO()
Image.open(paint).convert("RGB").save(buf, "JPEG", quality=93, subsampling=0)
drop = {im["bufferView"] for i, im in enumerate(doc["images"]) if i not in keep}
body, views, renum = bytearray(), [], {}
for i, v in enumerate(doc["bufferViews"]):
    if i in drop:
        continue
    part = buf.getvalue() if i == doc["images"][base]["bufferView"] else data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
    body += b"\0" * (-len(body) % 4)
    renum[i] = len(views)
    views.append({**v, "byteOffset": len(body), "byteLength": len(part)})
    body += part
body += b"\0" * (-len(body) % 4)
doc["images"][base]["mimeType"] = "image/jpeg"
imap = {o: k for k, o in enumerate(sorted(keep))}
used = [t for t, x in enumerate(doc["textures"]) if x["source"] in keep]
doc["images"] = [{**doc["images"][o], "bufferView": renum[doc["images"][o]["bufferView"]]} for o in sorted(keep)]
doc["textures"] = [{**doc["textures"][t], "source": imap[doc["textures"][t]["source"]]} for t in used]
mat["pbrMetallicRoughness"]["baseColorTexture"]["index"] = used.index(mat["pbrMetallicRoughness"]["baseColorTexture"]["index"])
if "emissiveTexture" in mat:
    mat["emissiveTexture"]["index"] = used.index(mat["emissiveTexture"]["index"])
for ac in doc["accessors"]:
    if "bufferView" in ac:
        ac["bufferView"] = renum[ac["bufferView"]]
doc["bufferViews"], doc["buffers"] = views, [{"byteLength": len(body)}]
js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
open(out, "wb").write(b"glTF" + struct.pack("<II", 2, 28 + len(js) + len(body)) + struct.pack("<I", len(js)) + b"JSON" + js + struct.pack("<I", len(body)) + b"BIN\0" + bytes(body))
print(out.rsplit("/", 1)[-1], len(raw) // 1024, "->", (28 + len(js) + len(body)) // 1024, "KB")
