# FlokkZ Toolkit

Mapping tool for the MTA:SA map editor. Six functions for DM / race maps in one window, no Lua knowledge needed. The scripts are written into your map automatically when you save it.

- **Jump:** the car flies from a marker to a target you choose. Height, speed, curves and the speed after landing can be adjusted. A stop marker stops the car and can hold it for up to 60 seconds, a boost marker makes it faster.
- **Backwards:** the marker shoots the car back to where it came from, as fast as it entered or at a speed you set.
- **Teleport:** the marker moves the car to another place.
- **SF:** slowbug fix. The marker brings the car back to a recorded flight path and, if you want, to the recorded rotation.
- **Blow:** blows up cars that go through very differently than you did, for example forwards instead of backwards. As a tube it can block a whole track, even on wallrides.
- **Writing:** puts text on the track, made of real objects or as glowing digital letters. Four fonts, arrows and a space key included.

## Installation

1. Download `FlokkZ_Toolkit_Pub.zip` from the [latest release](https://github.com/FlokkZ/FlokkZ_Toolkit/releases/latest).
2. Extract the folder `FlokkZ_Toolkit_Pub` into `server/mods/deathmatch/resources/`.
3. Type this into the server console, or as admin into the console in the game (F8):

```
refresh
aclrequest allow FlokkZ_Toolkit_Pub all
start FlokkZ_Toolkit_Pub
```

Requires MTA:SA 1.6 and the MTA map editor. In the editor, press **J** to place a marker and **Ctrl+J** to open the window. Everything else is explained in [README.txt](README.txt).

## Updates

The toolkit shows a notice when a new version is available. Install it as admin with `/toolkitupdate`.

## Credits

- Idea, design and testing: FlokkZ
- SF (slowbug fix): based on the idea of the original SF tool by krzy
- Programming help: Claude (AI assistant by Anthropic)
- Font: Noto Sans by The Noto Project Authors, SIL Open Font License 1.1
