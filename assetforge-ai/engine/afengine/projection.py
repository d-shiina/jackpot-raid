"""Shared projection for relief and albedo on sheet-generated meshes."""
import numpy as np


def bind_projection(mesh, positions, views, blur, passes):
    """Freeze reference coordinates and return mutually exclusive view shares.

    The material mixes left, back, front in that order. Convert absolute
    shares to conditional factors so each view contributes exactly the
    same weight to the painted colour and to the sculpted relief.
    """
    if not np.isfinite(positions).all():
        raise ValueError(f"{mesh.name}: invalid projection coordinates")
    ref = mesh.attributes.new("af_rest", "FLOAT_VECTOR", "POINT")
    ref.data.foreach_set("vector", np.ascontiguousarray(positions, dtype=np.float32).ravel())
    masks, scores = [], []
    for key in ("wf", "ws", "wb"):
        visible, cosine = views[key]
        mask = np.clip(blur(mesh, visible, passes), 0, 1) * (visible > 0)
        masks.append(mask)
        scores.append(mask * np.clip(cosine, 0, 1) ** 6)
    coverage = np.maximum.reduce(masks)
    total = np.maximum(sum(scores), 1e-10)
    front, side, back = [score * coverage / total for score in scores]
    remaining = np.ones_like(coverage)
    for key, share in (("wf", front), ("wb", back), ("ws", side)):
        factor = np.clip(share / np.maximum(remaining, 1e-7), 0, 1)
        if not np.isfinite(factor).all():
            raise ValueError(f"{mesh.name}: invalid projection mask")
        attr = mesh.attributes.new(key, "FLOAT", "POINT")
        attr.data.foreach_set("value", factor.astype(np.float32))
        remaining -= share
    return front, side, back
