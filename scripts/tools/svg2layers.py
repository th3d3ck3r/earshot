#!/usr/bin/env python3
"""Flatten the dualshock-tools controller SVGs into absolute path layers.

Every shape (path, circle, rect, ellipse, polygon) is converted to absolute
M/L/C/Z commands with all group/element transforms applied, then tagged with
a role from its ancestry:
  body     - whole-controller fill (DualShock 4 "Controller_infills")
  outline  - lines and decor drawn in the line colour
  fill:<B> - button B's fill, shown when pressed (e.g. fill:Cross, fill:L2)
  cap:<S>  - stick cap outline that moves with the stick (cap:L3 / cap:R3)

Usage: svg2layers.py input.svg  -> JSON on stdout
"""
import json, math, re, sys
import xml.etree.ElementTree as ET

NS = '{http://www.w3.org/2000/svg}'

# ---- transforms --------------------------------------------------------------

def mul(a, b):
    a0, a1, a2, a3, a4, a5 = a
    b0, b1, b2, b3, b4, b5 = b
    return (a0*b0 + a2*b1, a1*b0 + a3*b1, a0*b2 + a2*b3, a1*b2 + a3*b3,
            a0*b4 + a2*b5 + a4, a1*b4 + a3*b5 + a5)

IDENT = (1, 0, 0, 1, 0, 0)

def parse_transform(s):
    m = IDENT
    for name, args in re.findall(r'(\w+)\s*\(([^)]*)\)', s or ''):
        v = [float(x) for x in re.findall(r'-?[\d.]+(?:e-?\d+)?', args)]
        if name == 'translate':
            t = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == 'scale':
            sx = v[0]; sy = v[1] if len(v) > 1 else sx
            t = (sx, 0, 0, sy, 0, 0)
        elif name == 'rotate':
            a = math.radians(v[0]); c, s_ = math.cos(a), math.sin(a)
            t = (c, s_, -s_, c, 0, 0)
            if len(v) == 3:
                t = mul(mul((1, 0, 0, 1, v[1], v[2]), t), (1, 0, 0, 1, -v[1], -v[2]))
        elif name == 'matrix':
            t = tuple(v)
        else:
            raise ValueError('transform ' + name)
        m = mul(m, t)
    return m

def apply(m, x, y):
    return (m[0]*x + m[2]*y + m[4], m[1]*x + m[3]*y + m[5])

# ---- path parsing (to absolute M/L/C/Z) ------------------------------------

TOKEN = re.compile(r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')

def path_to_abs(d):
    toks = TOKEN.findall(d)
    out = []
    i = 0; cmd = None
    cx = cy = sx = sy = 0.0
    last_c2 = None; last_q = None
    def num():
        nonlocal i
        v = float(toks[i]); i += 1; return v
    while i < len(toks):
        if re.match(r'[A-Za-z]', toks[i]):
            cmd = toks[i]; i += 1
            if cmd in 'Zz':
                out.append(('Z',)); cx, cy = sx, sy; last_c2 = last_q = None
                continue
        rel = cmd.islower(); C = cmd.upper()
        if C == 'M':
            x, y = num(), num()
            if rel: x += cx; y += cy
            out.append(('M', x, y)); cx, cy = sx, sy = x, y
            cmd = 'l' if rel else 'L'; last_c2 = last_q = None
        elif C == 'L':
            x, y = num(), num()
            if rel: x += cx; y += cy
            out.append(('L', x, y)); cx, cy = x, y; last_c2 = last_q = None
        elif C == 'H':
            x = num() + (cx if rel else 0)
            out.append(('L', x, cy)); cx = x; last_c2 = last_q = None
        elif C == 'V':
            y = num() + (cy if rel else 0)
            out.append(('L', cx, y)); cy = y; last_c2 = last_q = None
        elif C == 'C':
            x1, y1, x2, y2, x, y = [num() for _ in range(6)]
            if rel: x1 += cx; y1 += cy; x2 += cx; y2 += cy; x += cx; y += cy
            out.append(('C', x1, y1, x2, y2, x, y)); last_c2 = (x2, y2); cx, cy = x, y; last_q = None
        elif C == 'S':
            x2, y2, x, y = [num() for _ in range(4)]
            if rel: x2 += cx; y2 += cy; x += cx; y += cy
            x1, y1 = (2*cx - last_c2[0], 2*cy - last_c2[1]) if last_c2 else (cx, cy)
            out.append(('C', x1, y1, x2, y2, x, y)); last_c2 = (x2, y2); cx, cy = x, y; last_q = None
        elif C == 'Q':
            qx, qy, x, y = [num() for _ in range(4)]
            if rel: qx += cx; qy += cy; x += cx; y += cy
            out.append(('C', cx + 2/3*(qx-cx), cy + 2/3*(qy-cy), x + 2/3*(qx-x), y + 2/3*(qy-y), x, y))
            last_q = (qx, qy); cx, cy = x, y; last_c2 = None
        elif C == 'T':
            x, y = num(), num()
            if rel: x += cx; y += cy
            qx, qy = (2*cx - last_q[0], 2*cy - last_q[1]) if last_q else (cx, cy)
            out.append(('C', cx + 2/3*(qx-cx), cy + 2/3*(qy-cy), x + 2/3*(qx-x), y + 2/3*(qy-y), x, y))
            last_q = (qx, qy); cx, cy = x, y; last_c2 = None
        elif C == 'A':
            raise ValueError('arc commands not supported')
    return out

# ---- primitive shapes --------------------------------------------------------

K = 0.5522847498

def ellipse(cx, cy, rx, ry):
    return [('M', cx + rx, cy),
            ('C', cx + rx, cy + K*ry, cx + K*rx, cy + ry, cx, cy + ry),
            ('C', cx - K*rx, cy + ry, cx - rx, cy + K*ry, cx - rx, cy),
            ('C', cx - rx, cy - K*ry, cx - K*rx, cy - ry, cx, cy - ry),
            ('C', cx + K*rx, cy - ry, cx + rx, cy - K*ry, cx + rx, cy),
            ('Z',)]

def rect(x, y, w, h, rx, ry):
    if rx <= 0 and ry <= 0:
        return [('M', x, y), ('L', x + w, y), ('L', x + w, y + h), ('L', x, y + h), ('Z',)]
    rx = min(rx or ry, w/2); ry = min(ry or rx, h/2)
    return [('M', x + rx, y), ('L', x + w - rx, y),
            ('C', x + w - rx + K*rx, y, x + w, y + ry - K*ry, x + w, y + ry), ('L', x + w, y + h - ry),
            ('C', x + w, y + h - ry + K*ry, x + w - rx + K*rx, y + h, x + w - rx, y + h), ('L', x + rx, y + h),
            ('C', x + rx - K*rx, y + h, x, y + h - ry + K*ry, x, y + h - ry), ('L', x, y + ry),
            ('C', x, y + ry - K*ry, x + rx - K*rx, y, x + rx, y), ('Z',)]

def shape_cmds(e):
    tag = e.tag.replace(NS, '')
    f = lambda k, d=0.0: float(e.attrib.get(k, d))
    if tag == 'path':
        return path_to_abs(e.attrib['d'])
    if tag == 'circle':
        return ellipse(f('cx'), f('cy'), f('r'), f('r'))
    if tag == 'ellipse':
        return ellipse(f('cx'), f('cy'), f('rx'), f('ry'))
    if tag == 'rect':
        return rect(f('x'), f('y'), f('width'), f('height'), f('rx'), f('ry'))
    if tag in ('polygon', 'polyline'):
        pts = [float(v) for v in re.findall(r'-?[\d.]+', e.attrib['points'])]
        cmds = [('M', pts[0], pts[1])] + [('L', pts[j], pts[j+1]) for j in range(2, len(pts), 2)]
        return cmds + ([('Z',)] if tag == 'polygon' else [])
    return None

def transform_cmds(cmds, m):
    out = []
    for c in cmds:
        if c[0] == 'Z':
            out.append(c); continue
        pts = c[1:]
        tp = []
        for j in range(0, len(pts), 2):
            tp += apply(m, pts[j], pts[j+1])
        out.append((c[0], *tp))
    return out

def fmt(cmds):
    parts = []
    for c in cmds:
        parts.append(c[0] + ' '.join(('%.2f' % v).rstrip('0').rstrip('.') for v in c[1:]))
    return ' '.join(parts)

# ---- roles ---------------------------------------------------------------------

SKIP = {'TriggerPercentages', 'L2_stop_slider', 'R2_stop_slider',
        'L2_stop_slider_handle', 'R2_stop_slider_handle'}

def role_for(ids):
    """ids: ancestor ids from outermost to innermost (including the element's own id)."""
    for i in reversed(ids):
        if i in SKIP:
            return None
    for i in reversed(ids):
        m = re.match(r'^(L3|R3)_outline_?$', i)
        if m and 'Controller' not in ids:      # moving cap outline (inside the L3/R3 group)
            return 'cap:' + m.group(1)
        m = re.match(r'^(.+?)_infill$', i)
        if m and m.group(1) not in ('Controller', 'Button'):
            return 'fill:' + m.group(1)
        if i == 'Controller_infills':
            return 'body'
    return 'outline'

def walk(e, m, ids, layers):
    tag = e.tag.replace(NS, '')
    if tag in ('style', 'defs', 'text', 'title'):
        return
    m = mul(m, parse_transform(e.attrib.get('transform')))
    own = e.attrib.get('id')
    ids = ids + ([own] if own else [])
    cmds = shape_cmds(e)
    if cmds is not None:
        role = role_for(ids)
        if role:
            layers.append({'role': role, 'd': fmt(transform_cmds(cmds, m))})
    for c in e:
        walk(c, m, ids, layers)

def convert(path):
    root = ET.parse(path).getroot()
    vb = [float(v) for v in root.attrib['viewBox'].split()]
    layers = []
    walk(root, IDENT, [], layers)
    # Merge consecutive layers with the same role to keep the output small.
    merged = []
    for l in layers:
        if merged and merged[-1]['role'] == l['role']:
            merged[-1]['d'] += ' ' + l['d']
        else:
            merged.append(dict(l))
    return {'viewBox': vb, 'layers': merged}

if __name__ == '__main__':
    json.dump(convert(sys.argv[1]), sys.stdout)
