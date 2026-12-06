<div align="center">

# RBXLRewind

The 2018 Roblox client, rebuilt for today's engine.

![Luau](https://img.shields.io/badge/Luau-00A2FF?style=flat-square&logo=lua&logoColor=white)
![Roblox Studio](https://img.shields.io/badge/Roblox_Studio-000000?style=flat-square&logo=roblox&logoColor=white)
![Era](https://img.shields.io/badge/era-2018-E2231A?style=flat-square)

</div>

RBXLRewind recreates the 2018 Roblox client on the current engine: the camera, the character controller, the top bar, the player list and the chat. Where the original 2018 CoreScripts could still run, they were ported directly. Everything else was rebuilt and tuned against measurements taken in a 2018 client build.

> [!NOTE]
> Measured against the 2018 client: wheel zoom steps from a 12.5-stud start are **12.50 → 16.17 → 20.41 → 25.30 → 30.96**, and the hold-to-rejump delay is **~55 ms**. RBXLRewind matches both.

## Features

| | |
|---|---|
| **Camera** | 2018 rotation math, RK4 step zoom, popper cam, character fade up close, and the original shift lock with its on-screen button. Gamepad support with the 2018 thumbstick curve and the R3 zoom toggle. |
| **Controls** | Humanoid-driven movement with the 2018 jump rules, snappy air control, classic truss climbing and 89° slopes. |
| **Top bar** | The name and health item from the 2018 `Topbar.lua`, the hurt overlay, and leaderstat columns. |
| **Player list** | Port of the 2018 `PlayerlistModule`: team grouping, team totals, stat sorting, membership icons and the player menu. |
| **Chat** | The 2018 Lua chat system and bubble chat. |
| **Cursor** | The 2018 arrow cursor, which switches to the hand over a `ClickDetector` in range. |

## Requirements

- R6 or R15 characters. R6 matches 2018 most closely.
- `TextChatService.ChatVersion` can stay at its default. RBXLRewind runs the legacy chat on its own and turns off the TextChatService window, input bar and bubbles.
- No third-party dependencies.

## Installation

### Rojo

The toolchain is pinned in `rokit.toml` (Rojo, Wally, Selene, StyLua).

```bash
rokit install
wally install
rojo serve
```

Connect with the Rojo plugin in Studio. To build a place file instead:

```bash
rojo build -o RBXLRewind.rbxl
```

### Manual

Copy the contents of `src/` into Studio so each item ends up here:

```
ReplicatedStorage
└── RewindCore
    └── Config                  ModuleScript

ServerScriptService
├── RewindServer                Script
└── ChatServiceRunner           Script (2018 chat server)

StarterPlayer
└── StarterPlayerScripts
    ├── RewindClient            LocalScript (entry point)
    │   ├── Util
    │   ├── Cursor
    │   ├── Freecam
    │   ├── Camera
    │   ├── Controls
    │   ├── Character
    │   ├── Health
    │   ├── TopbarLeaderstats
    │   ├── PlayerList
    │   └── PlayerDropDown
    └── RewindChat
        ├── ChatScript          LocalScript (2018 chat client)
        └── BubbleChat          LocalScript (2018 bubble chat)

Chat
├── ChatModules
├── ClientChatModules
└── ChatLocalization            LocalizationTable
```

### Repository layout

```
src/
├── ReplicatedStorage/      RewindCore
├── ServerScriptService/    RewindServer, ChatServiceRunner
├── StarterPlayerScripts/   RewindClient, RewindChat
└── Chat/                   ChatModules, ClientChatModules, ChatLocalization
default.project.json        Rojo project
wally.toml                  Wally manifest
rokit.toml                  Toolchain
selene.toml                 Linter config
stylua.toml                 Formatter config
```

At runtime the client disables the `Health` and `PlayerList` CoreGui types and deletes the developer `Freecam` GUI. No manual setup is needed.

## Architecture

`RewindClient` is the only client entry point. It requires each module in a fixed order and runs that module's `start()` on its own thread:

```
Freecam → Controls → Camera → Character → Health → PlayerList
```

Modules don't keep any state at the global level. All tuning values come from `RewindCore.Config`. The same config file is shared with `RewindServer`.

| Module | Responsibility |
|---|---|
| `Util` | Turns the modern PlayerModule input contexts on and off, disables CoreGui types (with retries), binds the 60 FPS render-step limiter, and holds the attribute names |
| `Cursor` | Picks the cursor image: raycasts against `ClickDetector`s within `MaxActivationDistance`, uses `CursorIcon` when one is set, and respects `Mouse.Icon` |
| `Freecam` | Removes `PlayerGui.Freecam` |
| `Camera` | 2018 camera, zoom, popper, character transparency, shift lock and gamepad input |
| `Controls` | Keyboard and gamepad movement through `Humanoid:Move`, plus the 2018 jump rules |
| `Character` | Per-character physics: air control, truss climbing, max slope, ragdoll disabled |
| `Health` | Top bar name and health item, and the hurt overlay |
| `TopbarLeaderstats` | Local player's stat columns in the top bar |
| `PlayerList` | Port of the 2018 `PlayerlistModule` |
| `PlayerDropDown` | Port of the 2018 `PlayerDropDown`, using today's `SetCore` prompts |

<details>
<summary><b>Camera</b></summary>

<br>

- **Binding.** Bound with `BindToRenderStep("RewindCamera", Enum.RenderPriority.Camera.Value)`. It switches `CameraType` from `Custom` to `Scriptable` and hands control back to Roblox whenever another script changes `CameraType`.
- **Modern camera input.** Turned off through `PlayerModule.InputContexts.CameraContext.Enabled`.
- **Rotation.** Uses the 2018 `rotateVector` math. Pitch is clamped to ±80°. Mouse sensitivity is `(4π, 1.9π)` radians per `1920×1200` pixels of movement.
- **Zoom.** `Early2018` (the default) uses the 2018 RK4 zoom integrator. `Late2018` uses a critically damped spring instead.
- **Popper.** `Camera:GetLargestCutoffDistance` with a restore rate of 0.3 studs per 60 Hz frame. The restore rate is scaled by frame time, so it behaves the same at any FPS.
- **Shift lock.** Applies a 1.75-stud right offset. While shift lock or first person is active, it sets `UserGameSettings.RotationType` to `CameraRelative`, so the engine turns the character to face the camera instantly.

All input goes through `ContextActionService` at priority 3000:

| Action | Inputs |
|---|---|
| `RewindCameraKeys` | `I`, `O`, `Left`, `Right`, `Comma`, `Period`, `PageUp`, `PageDown`, `ButtonR3` |
| `RewindShiftLock` | `LeftShift`, `RightShift` |
| `RewindCameraWheel` | Mouse wheel |
| `RewindCameraPan` | `MouseButton2`, `MouseButton3` |

</details>

<details>
<summary><b>Controls</b></summary>

<br>

- **Binding.** Bound at `Camera.Value + 2`. The modern character controls are turned off through `InputContexts.CharacterContext`. If that context is missing, it falls back to `PlayerModule:GetControls():Disable()`.
- **Jumping.** `Humanoid.Jump` is only set while the humanoid is not `Jumping`, `Freefall` or `Landed`. That reproduces the 2018 hold-to-rejump timing.

</details>

<details>
<summary><b>Top bar</b></summary>

<br>

The right-hand menu bar is rebuilt from the 2018 `Topbar.lua`:

- The bar is 36 px tall. The name item is 170 px wide.
- Leaderstat columns are 75 px wide with 2 px separators.
- Health colors use Shepard interpolation between red (0.1), yellow (0.5) and green (0.8).
- The hurt overlay plays when a single hit takes at least 5% of `MaxHealth`.

</details>

<details>
<summary><b>Player list</b></summary>

<br>

This is a port of the 2018 `PlayerlistModule`. It keeps the original entry layout, stat sorting (`IsPrimary`, then `Priority`, then the order stats were added), team grouping by `TeamColor`, team score totals, and the 12-character stat truncation.

- **Removed:** the Xbox, 10-foot and VR code paths, and follow relationships.
- **Left out:** the `PerformanceStats` offset.
- **Player menu:** `PlayerDropDown` calls `StarterGui:SetCore` with `PromptSendFriendRequest`, `PromptUnfriend`, `PromptBlockPlayer` and `PromptUnblockPlayer`. Block and friend status comes from `GetCore("GetBlockedUserIds")` and from the `Player(Un)Blocked` and `Player(Un)Friended` core events.

| Member | Description |
|---|---|
| `PlayerList.toggle()` | Show or hide the list |
| `PlayerList.isOpen()` | Whether the list is currently shown |
| `PlayerList.getStats()` | The current list of leaderstat columns |
| `PlayerList.LeaderstatsChanged` | Event, fires with the stat columns |
| `PlayerList.StatChanged` | Event, fires with `(statName, formattedValue)` for the local player |

</details>

## Configuration

Every setting lives in `ReplicatedStorage.RewindCore.Config`:

| Section | Notable keys |
|---|---|
| top level | `PaceAt60FPS`, `DisableFreecam` |
| `Server` | `WalkSpeed` (16), `JumpPower` (50), `Gravity` (196.2), `MaxSlopeAngle` (89), `RespawnTime` (5) |
| `Character` | `SnappyAirControl`, `AirStopOnRelease`, `ClassicTrussClimb`, `ClimbSpeedRatio` (0.7) |
| `Controls` | `HoldToRejump`, `GamepadDeadzone` |
| `Camera` | `ZoomStyle`, `DefaultZoom` (12.5), `ShiftLockEnabled`, `ShiftLockOffset`, `PopperEnabled`, `TransparencyEnabled`, the gamepad curve values |
| `Cursor` | `Enabled`, `DefaultIcon`, `ClickableIcon` |
| `Health` | Colors, `HurtOverlayThreshold`, `ColumnWidth` |
| `PlayerList` | `ToggleKey`, entry sizes, colors, `MaxLeaderstats`, `DropDownEnabled` |

### Runtime attributes

Other scripts can set these attributes on `Players.LocalPlayer`:

| Attribute | Type | Effect |
|---|---|---|
| `RewindCameraEnabled` | bool | `false` hands the camera back to the engine, e.g. for cutscenes |
| `RewindZoomStyle` | string | `"Early2018"` or `"Late2018"` |
| `RewindFaceCamera` | bool | Read-only. `true` while shift lock or first person is active |

```lua
local player = game:GetService("Players").LocalPlayer

player:SetAttribute("RewindCameraEnabled", false)
task.wait(5)
player:SetAttribute("RewindCameraEnabled", true)
```

## Differences from 2018

These are limited by the platform, meaning the APIs no longer exist or are reserved for Roblox's own scripts:

- No Follow or Report Abuse entries in the player menu.
- No friend-request-sent or friend-request-received icons. `Player:GetFriendStatus` isn't available to game scripts.
- The `Account: 13+` label is hidden. `Player:GetUnder13` isn't available to game scripts.
- `MembershipType.Premium` has no icon.

On touch-only devices, the camera and controls modules don't start, so mobile players get the engine defaults.

## Credits

`ChatScript`, `BubbleChat`, `ChatServiceRunner`, the chat modules, and the ported player list and top bar logic are derived from Roblox's 2018 CoreScripts. All rights to that code belong to Roblox Corporation.

<sub>RBXLRewind is not affiliated with or endorsed by Roblox.</sub>
