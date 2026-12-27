# Asterion 0.6.0 drone elimination

The connected station has two spawn points. Walking through the rear doorway preserves the round and loose cargo. The atrium hides the counter and results, suppresses drone motor sounds and excludes plaza shots from scoring. The round clock continues after the first shot while drones remain. Restarting in the bay rebuilds the scene.

The shared `hold.gd` base adds `drill.gd` to the cargo bay. Six unarmed drones hover in separate lanes, dart and dodge near misses. The eye ray includes layer 2 for firing and reticle alignment. Movement and cargo queries retain their original mask. A front optic hit destroys the drone immediately. Otherwise it takes three hits. Damage triggers flicker, wobble and sparks.

The first live shot starts the clock. Each successful hit counts once. Accuracy is hits divided by shots. The final kill freezes time and displays accuracy. MORE → RESTART DRILL or desktop T reloads the scene. The reload also resets cargo and player position.

The weapon uses existing recoil, a brief muzzle light and tracer. Impacts throw sparks. Destruction adds light, expanding flashes, smoke, bouncing fragments and impulses to nearby cargo. Fragments take gravity at spawn. Godot synthesizes four positional effects locally.

## Nord 4 playtest

Deepak moved between firing positions, tried both weapons and replayed to improve time and accuracy. Difficulty felt manageable. Drones blended into the bay. Sound and effects could improve. Deferred ideas include pale armour, brighter optics, thruster plumes, navigation lights, personal bests and armed opponents. Keep the original drill available for comparison.

The drill test exercises misses, three body hits, optic kills, accuracy, timer stop and touch restart. It does not assess visual clarity or sound quality.
