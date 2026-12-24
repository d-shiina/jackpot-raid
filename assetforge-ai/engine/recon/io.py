"""Blender を通した画像の読み書き。"""
import bpy
import numpy as np


def load(path):
    """[上から下, 横, RGBA]。色は sRGB の値のまま。"""
    im = bpy.data.images.load(str(path))
    im.colorspace_settings.name = "Non-Color"
    a = np.empty(len(im.pixels), np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(im.size[1], im.size[0], 4)[::-1]
    bpy.data.images.remove(im)
    return a


def save(path, a, color=True):
    """[上から下, 横, (RGB)]。値はそのまま書く。"""
    a = np.asarray(a, np.float32)
    if a.ndim == 2:
        a = np.repeat(a[..., None], 3, 2)
    h, w = a.shape[:2]
    px = np.ones((h, w, 4), np.float32)
    px[..., :a.shape[2]] = a
    im = bpy.data.images.new("out", w, h, alpha=a.shape[2] == 4)
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(px[::-1].ravel())
    im.filepath_raw = str(path)
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
