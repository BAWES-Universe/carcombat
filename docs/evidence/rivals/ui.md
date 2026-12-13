# Online room UI previews

These are **offline simulations** in Godot 4.6.3 at 1280×720. The test opens the real room menu and lobby, supplies local match rows and simulates keyboard, mouse and gamepad controls. It captures the requested launch options in memory. The Maincloud label shows the chosen destination. The test makes no connection and the example code cannot be used as an invite.

| Preview | What to check |
| --- | --- |
| [Hosting co-op](rivals-host-fixture.jpg) | Two local players, six AI seats and the Ace setting at Shuwaikh Port. |
| [Co-op lobby](rivals-couch-fixture.jpg) | Human teammates together, allied and opposing AI marked separately. P2 changed chassis and readied up without changing P1. |
| [Hosting Dust Crown](rivals-crown-fixture.jpg) | One local player, 31 AI seats and the countdown roster lock on Wafra Frontier. |
| [Full starting grid](rivals-roster-fixture.jpg) | Two humans and 30 AI drivers fit the same screen. Only the local driver's 3D preview is rendered. |

Run the checks from the imported project with `godot --headless --path . -s tools/rivals_ui_test.gd`. For images, run the following on a graphical desktop and use the four paths printed by the test.

```sh
godot --path . --resolution 1280x720 --fixed-fps 60 \
  --rendering-method gl_compatibility --rendering-driver opengl3 \
  -s tools/rivals_ui_test.gd -- --proof
```

The captures use the project's own artwork, car models, fonts and portraits credited in [asset credits](../../../assets/CREDITS.md). Rendering used Xvfb and Mesa llvmpipe. Validate the live server and physical controller assignments separately.
