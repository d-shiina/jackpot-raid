"""Explicit bevelled cuts in rest coordinates, independent of texture luminance."""
import numpy as np


def stroke(x, y, path):
    d = np.full_like(x, np.inf)
    for (a,b),(c,e) in zip(path,path[1:]):
        u,v = c-a,e-b
        t = np.clip(((x-a)*u+(y-b)*v)/max(u*u+v*v,1e-10),0,1)
        d = np.minimum(d, np.hypot(x-a-u*t,y-b-v*t))
    return d


def channel(distance, flat, rim):
    t = np.clip((rim-distance)/(rim-flat),0,1)
    return t*t*(3-2*t)


def carving_field(profile, name, xyz):
    x,y,z = xyz.T
    if profile == "moss" and name == "body":
        # The original spiral is already recessed. Cut a second bevel
        # around its tablet, leaving the existing glyph untouched.
        radius = np.maximum(abs(x-.13),abs(z-1.16))
        return .048*channel(abs(radius-.667),.012,.048)*(y<-.65)
    if profile == "mol" and name == "body":
        # Circular inlay with twelve staggered block joints.
        r = np.hypot(x,z-2.19)
        a = np.arctan2(z-2.19,x)
        seam = r*abs(np.sin(a*6))/6
        ring = channel(abs(r-1.105),.016,.055)
        joints = channel(seam,.012,.048)*channel(abs(r-1.28),.115,.165)
        return .066*np.maximum(ring,joints)*(y>1.25)
    if profile == "mol" and name.startswith("Arm."):
        # A continuous meander across the curved exterior of each pauldron.
        u = y+.05
        v = z-(2.98-.43*u*u)
        d = abs(abs(v)-.28)
        motif = [(-.29,-.16),(-.29,.17),(.23,.17),(.23,-.14),(-.09,-.14),(-.09,.025),(.075,.025)]
        for center in (-.64,0,.64):
            d = np.minimum(d,stroke(u-center,v,motif))
        return .065*channel(d,.014,.046)*channel(abs(u),.89,1.01)*np.clip((abs(x)-2.16)/.25,0,1)
    return np.zeros_like(x)


def carve(objects, profile):
    report = {}
    for obj in objects:
        me = obj.data
        rest = me.attributes.get("af_rest")
        if rest is None or obj.active_material.name != "proj":
            continue
        xyz = np.empty((len(me.vertices),3),np.float32)
        rest.data.foreach_get("vector",xyz.ravel())
        depth = carving_field(profile,obj.name,xyz)
        if not depth.any():
            continue
        # Displace parallel to the local projection axis. This keeps the
        # engraved walls from folding into one another on small strokes.
        points = np.empty_like(xyz)
        me.vertices.foreach_get("co",points.ravel())
        if obj.name.startswith("Arm."):
            sign = np.sign(xyz[:,0])
            outward = np.clip((abs(xyz[:,0])-2.39)/.15,0,1)
            depth *= outward
            points[:,0] -= sign*depth
        else:
            points[:,1] -= np.sign(xyz[:,1])*depth
        if not np.isfinite(points).all():
            raise ValueError(obj.name)
        me.vertices.foreach_set("co",points.ravel())
        me.update()
        report[obj.name] = dict(vertices=int((depth>.001).sum()), max_depth=float(depth.max()))
    return report
