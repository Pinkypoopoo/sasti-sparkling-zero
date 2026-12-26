# Windows and Linux: one page, a plan only (2026-12-26)

**What already works today** (played daily on this Linux laptop, started from the engine, not from an exported file):
| | state |
|---|---|
| Fight, menus, all arenas, all looks up to TARGET | works, 60 fps at 4590 x 2580 on a Quadro T2000 (`tools/tier_bench.gd`) |
| Keyboard | W A S D, Space jump, Shift dash, Tab lock, J or click attack, K or right click heavy, F or L guard, Q + E spells, V art, U aura, X weapon, G gate, C view |
| Mouse | turns the camera, clicks strike, free in menus (`pc_mouse_look_sens`) |
| Teaching fight | already says keys instead of thumbs when a keyboard is used |
| Saves, settings, tuning tabs | works, in the user folder |
| Linked match in the same network | works between two copies on one PC and with phones |

**What is missing:**
1. **Export presets.** There are three (Android, iOS, Web), none for Windows or Linux, and the export templates for both are not on this laptop (free download from godotengine.org, about 1 GB). *Needs no account and no money.*
2. **Controller.** Not one line exists: no stick, no button. This is the biggest piece.
3. **Rebinding.** Keys are fixed in the code of two scripts. They have to become named actions first; the controller needs that too.
4. **Window.** No full screen switch, no choice of size, no "quit" on Esc in a fight.
5. **Touch buttons on the screen.** They are drawn on a PC too; they should disappear when a key, a mouse or a controller is used.
6. **The patch system** gives phones their updates. For PC the simplest is a new zip per version; the same patches would work, but nobody has tried.
7. **Windows itself** has never run it. Godot draws with Direct3D 12 there (`rendering_device/driver.windows`), our shaders were only ever compiled for Vulkan.

**Controller layout (proposal):**
| | |
|---|---|
| left stick / right stick | run / camera, right stick pressed = lock |
| X light, Y heavy, A jump, B dash | the thumb never leaves the four |
| RB guard, tapped at the right moment = parry | |
| LB hold = gather a blast, + X Y A B = the four elements | |
| RT art, LT weapon | |
| Start menu, Back view | |

**Order of work, each step playable on its own:**
| step | what | my own work, roughly |
|---|---|---|
| 1 | named actions, rebinding page, touch buttons hide themselves | small |
| 2 | Linux build: preset, template, full screen and size, tested here | small |
| 3 | controller with the layout above, lock and camera feel tuned with you | medium: needs your hands |
| 4 | Windows build from here (Godot can do that on Linux) and a test on a real Windows PC | small here, but **needs a Windows PC of yours or a friend's** |
| 5 | GitHub builds both on every release, like the iPad file | small |

**Not needed and not planned:** a shop page, an installer, a signature. Windows will warn about an unknown publisher until the file is signed; a certificate costs money every year, so that is your decision, later.

**To decide by you:** 1. may I download the export templates (about 1 GB)? 2. do you have a controller, and which one? 3. who has a Windows PC for step 4?
