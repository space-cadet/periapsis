# Pilot movement and animation

## From input to motion

Both native scenes use the controller in `game/lab.gd`. Each physics tick updates movement, held cargo, the camera and then the suit. `game/hold.gd` extends movement for Asterion. Desktop and [touch controls](mobile-controls.md) share the same actions. Space throws held cargo first. That press stays consumed until release so a throw cannot turn into a jump or upward thrust.

The pilot is a CharacterBody3D with its origin at the soles. A single upright capsule, radius 0.37 m, drives contact. Walking targets 4.6 m/s with a horizontal acceleration limit of 22 m/s² across both axes. Empty-handed sprint targets 6.8 m/s. A jump starts at 4.4 m/s under gravity. The controller remembers a jump press for 105 ms and allows 75 ms after leaving the floor.

## Traversal decisions

- **Stairs.** The 0.20 m risers meet the rounded foot of the capsule. For rise $h$ and radius $r$, the upward component of the contact normal is $(r-h)/r$. A 0.22 m allowance sets both the floor angle threshold and downward snap. This affects all inclined contacts. Keep the 0.24 m obstruction test when changing it.
- **Low passages.** The bridge leaves 1.72 m clear. Standing height is 1.84 m and crouched height is 1.20 m. Lowering the capsule center keeps the feet fixed. Releasing crouch checks 0.65 m upward clearance before standing. The eye moves between 1.58 and 0.98 m. Entering crouch above 5.2 m/s on the ground starts a decelerating slide.
- **Climbing.** Forward probes at three heights reach 0.95 m. Only registered hull shapes in `grips` qualify. The face normal fixes the offset from the wall. The width limits sideways movement, and the top sets the hanging height. Stop moving to hang, use Space at the lip to pull up or Q to drop.
- **Mantling and vaulting.** Low consoles and railings use an upward sweep followed by a forward sweep. Both must fit before motion starts. A collision during the move cancels the remaining path. In free drift the pilot instead grips fixed structure, moves tangentially and pushes away along the contact normal.

## View and suit

The head defines aim. A 0.15 m sphere checks the trailing camera path. When there is less than 0.8 m of useful room the view returns to the eyes. Orbit starts in front and moves independently of aim. A separate box checks the equipped model and the space between it and the eye.

`game/suit.gd` places the torso using velocity, acceleration, posture and landing speed. The 28-bone orbital operative faces positive Z in the GLB. A half turn aligns it to the controller. The solver uses the separate upper and lower rest lengths for each limb and rotates bones toward a knee or elbow bend target. The game owns equipment, so the imported rifle attachment is hidden. The authored helmet and low-ready clips are not triggered. Boot rays sample local floor height in third person. Separate first-person sleeves follow the grip points. The visual limbs do not apply forces. Lean is automatic. Manual peeking and physical limb collisions remain open.

Use `game/tests/lab_test.gd`, `traversal_test.gd`, `pilot_test.gd` and `hold_test.gd` in the same directory for contact, pose, route and drift checks. See [physics](physics.md) for limits of the model.

## Operative compatibility

The third-person driver in `game/suit.gd` targets the integrated 28-bone operative. First-person motion remains procedural. Agy's second model adds curved armour, flexible joints, articulated gloves, a bubble visor, facial detail, a rail rifle and a holstered sidearm. Its authored actions are `LowReady`, `HelmetClosed` and `Rest_Pose`. Before substitution, compare bone names, rest transforms, scale and attachments against the driven poses. Check hand contact, visor clearance and feet under movement. Render review alone leaves these runtime checks open.
