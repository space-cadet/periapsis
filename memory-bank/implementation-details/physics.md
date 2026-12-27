# Native cargo physics

## Frame and units

The cargo bay defines a fixed ship frame. Positions use metres, time uses seconds and masses use kilograms. Godot advances physics at 90 Hz. Deck up is +Y and local forward is −Z. The ship has no simulated rotation or orbital acceleration in this room. The [browser experiment](ship.md) has its own planar model and timestep.

| Preset | Downward acceleration (m/s²) |
|---|---:|
| Earth | 9.81 |
| Mars | 3.71 |
| Moon | 1.62 |
| Zero gravity | 0 |

Changing the preset wakes cargo and scales each body's gravity relative to the engine default. It changes acceleration while preserving existing velocity. In zero gravity the boots approximate deck attraction at 6 m/s² with horizontal braking. They cannot attach to arbitrary walls.

## Impulses and rotation

For an isolated impulse $\mathbf J$ at displacement $\mathbf r$ from the centre of mass,

$$
\Delta\mathbf v = \mathbf J/m, \qquad
\Delta\mathbf L = \mathbf r \times \mathbf J.
$$

Rifle and pistol hits apply 8 and 4 N·s respectively at the hit point. Off-centre hits can spin a body. Godot derives inertia from mass and collision geometry. A throw applies 55 N·s centrally along the aim direction. Existing spin persists. The values below are changes in speed along the impulse axis, before other forces and contacts.

| Body | Mass | Change (m/s) |
|---|---:|---:|
| Light locker | 8 kg | 6.875 |
| Heavy locker | 32 kg | 1.71875 |
| Free pilot, opposite direction | 100 kg assumed | 0.55 |

Grounded boots absorb recoil. The controller applies opposite linear recoil when boots are released or the pilot is airborne. Ground movement can brake that recoil. The pilot has no simulated moment of inertia. Weapon kick changes aim and visual pose separately.

## Assisted handling

Grab uses a 4.5 m sight line. The target lies 2 m ahead of the eye. With displacement $\mathbf e$ from cargo to target, the applied force is

$$
\mathbf F = m[30\mathbf e + 9(\mathbf v_{pilot}-\mathbf v_{cargo}) + g\hat{\mathbf y}].
$$

The gains have units s⁻² and s⁻¹. Scaling by mass gives similar tracking across masses. The upward term compensates gravity. The hold releases beyond 4 m of error. Manual rotation changes angular velocity directly. This assisted hold supplies external force and torque, so momentum comparisons should isolate the throw itself.

## Drift and tests

With boots released at zero gravity, local thrust accelerates at 3.5 m/s². Turning changes the next thrust direction while existing velocity coasts in ship coordinates. The controller caps speed at 12 m/s. Roll rotates view and thrust axes while the capsule stays upright. A grip arrests motion and release sets outward speed to 3 m/s. These are control assists.

`game/tests/lab_test.gd` compares throws across both locker masses, gravity and boots. `game/tests/hold_test.gd` checks wall traversal, push-off and roll. Future rotational tests should compare centre and end hits on the same spar while separated from walls. Articulated restraints, pilot angular recoil and atmospheric drag remain outside the native model.
