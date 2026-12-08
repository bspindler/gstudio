# hyperline, night of 2026-12-07

## Run run-2026-12-08T06-07-22-339Z

**Hyperline: stays 0.25.6.**
- The dark navy backing behind 'Tap to jump' (HAL-407) was built with your camera and the synthwave colours untouched, and scored 96.32 after the build. It was dropped only because the baseline score on main timed out.
- The controls-check screenshot timeout (HAL-406) couldn't be reproduced: there is no Chromium in the sandbox, and no game-side cause was found.

Next: rebuild HAL-407 once baselines score again, and rerun the controls check outside the sandbox.

Changes:
- HAL-406 fix(hyperline): Fix the controls check timing out on its Hyperline screenshot: **discarded** (implementer blocked: Cannot reproduce (Chromium will not launch in the sandbox) and no game-side cause found: the check screenshots the #game canvas, which the .go opacity flicker does not move, and 20,000 random course seeds showed no hang; rerun the controls check outside the sandbox and, if it fa)
- HAL-407 polish(hyperline): Put a soft dark backing behind the 'Tap to jump' hint on the ready screen: **discarded** (0.25.7) (hyperline: no baseline to compare against)
