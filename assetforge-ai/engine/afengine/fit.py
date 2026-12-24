"""Four-view silhouette fitting. All displacements are in Blender world units."""
import numpy as np

NAMES = ("front","left","back","right")


def calibration(profile):
    if profile == "mol":
        return [(.07,2.245),(0,2.245),(-.05,2.22),(-.30,2.22)]
    return [(.05,2.195),(.52,2.195),(-.05,2.12),(-.17,2.12)]


def row_edges(mask, offset, reverse):
    """Convert horizontal mask runs to signed world-space bounds per row."""
    if reverse:
        mask = mask[:,::-1]
    w = mask.shape[1]
    bounds = np.stack([mask.argmax(1), w-mask[:,::-1].argmax(1)],axis=1)
    bounds = (bounds-w/2)/100 + offset
    bounds[mask.sum(1)<12] = np.nan
    return bounds


def fit_fields(profile, masks):
    grid = np.arange(480)/100
    errors = []
    for i,(offset,center) in enumerate(calibration(profile)):
        ref,rendered = masks[NAMES[i]]
        a,b = [row_edges(m,offset,i>=2) for m in (ref,rendered)]
        rows = np.rint((grid-center)*100+len(a)/2-.5).astype(int)
        err = (a-b)[np.clip(rows,0,len(a)-1)]
        err[~np.isfinite(err) | (abs(err)>.32)] = 0
        errors.append(err)
    kernel = np.hanning(39)
    kernel /= kernel.sum()
    fields = []
    for axis in (0,1):
        delta = np.clip((errors[axis]+errors[axis+2])*.42,-.115,.115)
        fields.append([np.convolve(col,kernel,"same") for col in delta.T])
    return grid,fields


def adjust(points,profile,grid,fields):
    result = points.copy()
    z = points[:,2]
    # Avoid the feet, leaf tips, centre of the face and the drum mechanism.
    vertical = np.clip((z-.03)/.25,0,1)*np.clip(((3.92 if profile=="mol" else 3.16)-z)/.42,0,1)
    for i,(lo,hi) in enumerate(fields):
        x = points[:,i]
        radius = ((3.15,2.35) if profile=="mol" else (1.46,1.38))[i]
        t = np.clip((abs(x)/radius-.42)/.52,0,1)
        weight = t*t*(3-2*t)*vertical
        if profile=="mol" and i==1:
            weight *= np.where(x<0,np.clip((abs(points[:,0])-1.65)/.5,0,1),1)
        shift = np.where(x<0,np.interp(z,grid,lo),np.interp(z,grid,hi))
        result[:,i] += shift*weight
    return result


