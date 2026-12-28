"""Run in Blender background mode:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/anya.py
Anya faces -Y in Blender (+Z up). Dimensions in centimetres, soles at z = 0.
"""
import sys
from pathlib import Path
from math import pi, sin, cos
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
from robot_parts import V, joint, grid, oval, rod, finish, palette


def add_mat(name, rgb, metal=0.0, rough=0.55, emit=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes['Principled BSDF']
    color = [pow(c / 255, 2.2) for c in bytes.fromhex(rgb)] + [1.0]
    mat.diffuse_color = color
    shader.inputs['Base Color'].default_value = color
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = rough
    if emit > 0.0:
        shader.inputs['Emission Color'].default_value = color
        shader.inputs['Emission Strength'].default_value = emit
    palette[name] = mat


add_mat('Coat', 'e4e1d1', 0.04, 0.62)
add_mat('CoatTrim', '256078', 0.12, 0.55)
add_mat('Undershirt', '1c3647', 0.05, 0.68)
add_mat('Trousers', '264f63', 0.05, 0.65)
add_mat('Skin', 'ad6746', 0.0, 0.52)
add_mat('Hair', '1e181a', 0.04, 0.58)
add_mat('Boot', '1d232b', 0.18, 0.58)
add_mat('Copper', 'ea944b', 0.65, 0.32)
add_mat('Glove', '25323d', 0.08, 0.64)
add_mat('EyeWhite', 'f2f2ee', 0.0, 0.22)
add_mat('Iris', '36241c', 0.05, 0.15)
add_mat('CyanGlow', '6cf6ef', 0.1, 0.18, 2.2)


def box(p, c, size, mat, r=0.55):
    half = V(size) * 0.5
    r = min(r, min(half) * 0.9)
    inner = half - V((r,) * 3)
    for axis in range(3):
        for sign in (-1, 1):
            def surface(u, v):
                q = V()
                q[axis] = sign * half[axis]
                for i, w in [((axis + 1) % 3, u), ((axis + 2) % 3, v)]:
                    q[i] = (-half[i], -inner[i], inner[i], half[i])[round(w * 3)]
                q[(axis + 1) % 3] *= sign
                t = V(max(-h, min(h, x)) for x, h in zip(q, inner))
                return V(c) + t + (q - t).normalized() * r
            grid(p, mat, 3, 3, surface, False)


# Pelvis & utility belt
pelvis = joint('Pelvis', (0, 0, 92))
oval(pelvis, (0, 0, 92), (16.5, 11.5, 11.0), 'Trousers', 20)
rod(pelvis, (0, 0, 96), (0, 0, 104), 14.5, 'Undershirt', 13.8, 18, 0.78)
# Utility belt + copper buckle + side pouches
rod(pelvis, (0, 0, 98.5), (0, 0, 102.5), 15.6, 'Boot', 15.6, 20, 0.76)
box(pelvis, (0, -12.6, 100.5), (6.4, 2.4, 4.2), 'Copper', 0.4)
for s in (-1, 1):
    box(pelvis, (s * 16.2, -1.0, 99.0), (4.6, 7.6, 8.2), 'CoatTrim', 0.8)
    box(pelvis, (s * 17.8, -1.0, 101.6), (1.8, 5.4, 1.4), 'Copper', 0.25)

# Split rear field-coat tail so thighs swing freely
coat_back = joint('CoatBack', (0, 10.5, 98), pelvis)
box(coat_back, (0, 11.2, 82), (28.0, 4.0, 32.0), 'Coat', 1.4)
box(coat_back, (0, 12.6, 67.5), (27.6, 1.8, 3.6), 'CoatTrim', 0.5)
for s in (-1, 1):
    box(coat_back, (s * 14.2, 5.8, 84), (3.8, 12.5, 28.0), 'Coat', 1.1)
    box(coat_back, (s * 14.8, 5.8, 71.5), (2.4, 11.8, 2.8), 'CoatTrim', 0.4)

# Torso with open-front field coat over dark undershirt
torso = joint('Torso', (0, 0, 102), pelvis)
rod(torso, (0, 0, 103), (0, 0, 141), 13.6, 'Undershirt', 15.8, 20, 0.72)
oval(torso, (0, -1.8, 129), (15.4, 10.5, 11.5), 'Undershirt', 18)
# Left and right open coat lapels / panels
for s in (-1, 1):
    box(torso, (s * 10.2, -1.2, 122), (12.2, 19.6, 38.0), 'Coat', 2.2)
    box(torso, (s * 4.9, -10.8, 123), (2.6, 2.6, 34.0), 'CoatTrim', 0.5)
    # Shoulder yoke cap
    oval(torso, (s * 16.5, 0, 141), (7.6, 9.2, 5.2), 'CoatTrim', 16)
# Back panel connecting coat sides
box(torso, (0, 6.2, 123), (29.0, 9.4, 38.0), 'Coat', 2.2)
# Chest station insignia badge (copper + glowing cyan LED strip)
box(torso, (8.6, -11.4, 132.5), (6.2, 1.8, 4.2), 'Copper', 0.35)
box(torso, (8.6, -12.3, 132.5), (4.2, 0.6, 1.1), 'CyanGlow', 0.15)
# Collar wrap
rod(torso, (0, 0.5, 139.5), (0, 0.2, 146.5), 11.2, 'CoatTrim', 9.2, 18, 0.9)

# Dorsal biologist FieldPack with cyan specimen canister & sensor rod
pack = joint('FieldPack', (0, 13.5, 126), torso)
box(pack, (0, 15.0, 126), (22.0, 10.5, 27.0), 'CoatTrim', 2.0)
box(pack, (0, 20.6, 128), (15.0, 2.4, 12.0), 'Boot', 0.6)
rod(pack, (-6.2, 17.8, 117), (-6.2, 17.8, 137), 3.1, 'CyanGlow', 3.1, 14)
for zc in (117.5, 127.0, 136.5):
    rod(pack, (-6.2, 17.8, zc - 1.1), (-6.2, 17.8, zc + 1.1), 3.6, 'Copper', 3.6, 14)
# Sensor antenna rod
rod(pack, (7.6, 18.0, 138), (8.2, 18.8, 155), 0.75, 'Boot', 0.45, 10)
oval(pack, (8.2, 18.8, 155.5), (1.3, 1.3, 1.3), 'CyanGlow', 10)

# Neck & sculpted Head
neck = joint('Neck', (0, 0, 145), torso)
rod(neck, (0, 0.2, 144), (0, -0.3, 154), 5.6, 'Skin', 5.1, 16)

head = joint('Head', (0, 0, 154), neck)
oval(head, (0, -0.2, 164.5), (10.2, 11.4, 11.8), 'Skin', 24)
# Tapered jaw / chin
oval(head, (0, -4.6, 157.8), (6.4, 6.2, 5.2), 'Skin', 18)
# Subtle nose bridge & brow ridge
box(head, (0, -11.5, 162.8), (2.2, 3.0, 4.4), 'Skin', 0.65)
box(head, (0, -10.4, 166.8), (11.6, 2.2, 1.8), 'Skin', 0.55)
# Eyes (white sclera + dark iris)
for s in (-1, 1):
    oval(head, (s * 4.0, -9.8, 164.8), (2.0, 1.3, 1.35), 'EyeWhite', 12)
    oval(head, (s * 4.0, -10.85, 164.8), (0.95, 0.55, 0.95), 'Iris', 10)
    # Ears
    oval(head, (s * 10.1, 0.3, 163.5), (1.4, 2.2, 3.2), 'Skin', 10)
# Comms earpiece with tiny cyan LED on right ear
oval(head, (11.4, -0.2, 163.4), (1.2, 2.4, 2.6), 'Boot', 10)
oval(head, (12.4, -1.0, 163.4), (0.55, 0.65, 0.65), 'CyanGlow', 8)
# Hair cap + side-swept fringe + tied low bun
oval(head, (0, 1.0, 167.2), (11.0, 12.1, 10.4), 'Hair', 22)
box(head, (-3.2, -7.8, 171.6), (13.0, 7.2, 4.4), 'Hair', 1.7)
oval(head, (7.6, -3.5, 168.5), (4.6, 6.2, 6.4), 'Hair', 14)
oval(head, (-7.8, -2.5, 168.2), (4.4, 6.4, 6.6), 'Hair', 14)
bun = joint('HairBun', (0, 10.5, 160.5), head)
rod(bun, (0, 8.6, 161.2), (0, 11.4, 160.0), 3.6, 'CoatTrim', 3.4, 14)
oval(bun, (0, 14.2, 159.4), (5.5, 5.1, 5.2), 'Hair', 16)

# Articulated Arms & Legs (s = -1 is L, s = +1 is R)
for s, side in [(-1, 'L'), (1, 'R')]:
    sh = V((s * 21.0, 0.0, 140.0))
    el = V((s * 22.0, 0.0, 114.0))
    wr = V((s * 22.0, -2.0, 90.0))

    shoulder = joint('Shoulder_' + side, sh, torso)
    oval(shoulder, sh, (6.0, 6.0, 5.8), 'Coat', 14)
    rod(shoulder, sh, el, 5.2, 'Coat', 4.4, 14)

    elbow = joint('Elbow_' + side, el, shoulder)
    oval(elbow, el, (4.4, 4.4, 4.4), 'CoatTrim', 12)
    rod(elbow, el, wr + V((0, 0.3, 3.0)), 4.3, 'Coat', 3.5, 14)
    # Copper cuff ring
    rod(elbow, wr + V((0, 0.4, 4.4)), wr + V((0, 0.1, 1.4)), 3.9, 'Copper', 3.8, 14)

    hand = joint('Hand_' + side, wr, elbow)
    oval(hand, wr + V((0, -0.3, -3.5)), (3.3, 2.3, 4.2), 'Glove', 12)
    box(hand, wr + V((-s * 3.1, -1.6, -2.8)), (1.8, 1.8, 4.0), 'Skin', 0.45)
    for fi in range(4):
        fx = wr.x + (fi - 1.5) * 1.35 * s
        rod(hand, (fx, wr.y - 0.6, wr.z - 6.8), (fx, wr.y - 0.8, wr.z - 10.6), 0.72, 'Skin', 0.56, 8)

    if side == 'L':
        tablet = joint('FieldTablet', (wr.x - 1.5, wr.y - 4.5, wr.z - 6.0), hand)
        box(tablet, (wr.x - 1.5, wr.y - 5.2, wr.z - 6.0), (14.5, 1.3, 19.5), 'Boot', 0.45)
        box(tablet, (wr.x - 1.5, wr.y - 5.95, wr.z - 6.0), (12.1, 0.4, 16.5), 'CyanGlow', 0.15)

    hp = V((s * 10.5, 0.0, 90.0))
    kn = V((s * 10.5, 0.0, 49.0))
    ak = V((s * 10.5, 0.0, 11.0))

    hip = joint('Hip_' + side, hp, pelvis)
    oval(hip, hp, (7.6, 7.6, 7.2), 'Trousers', 14)
    rod(hip, hp, kn, 7.2, 'Trousers', 5.6, 16)
    # Subtle knee seam pad
    oval(hip, kn + V((0, -4.6, 2.5)), (3.8, 2.0, 4.2), 'Boot', 10)

    knee = joint('Knee_' + side, kn, hip)
    oval(knee, kn, (5.5, 5.5, 5.5), 'Trousers', 12)
    rod(knee, kn, ak + V((0, 0, 2.5)), 5.3, 'Trousers', 4.1, 14)
    # Ankle cuff / boot collar
    rod(knee, ak + V((0, 0, 5.2)), ak + V((0, 0, 1.2)), 4.6, 'CoatTrim', 4.4, 14)

    ankle = joint('Ankle_' + side, ak, knee)
    # Sculpted field boot resting cleanly at z = 0
    box(ankle, (s * 10.5, -2.5, 5.0), (9.8, 17.4, 10.0), 'Boot', 1.6)
    oval(ankle, (s * 10.5, -9.8, 4.2), (4.6, 4.4, 3.6), 'Boot', 12)
    # Heel lift + copper sole trim (bottom strictly at z = 0)
    box(ankle, (s * 10.5, -2.8, 1.4), (10.2, 18.2, 2.8), 'Copper', 0.5)
    box(ankle, (s * 10.5, 3.6, 2.8), (9.4, 6.2, 2.4), 'Boot', 0.6)

finish('anya')
