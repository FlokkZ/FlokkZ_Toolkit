===============================================================================
 FlokkZ Toolkit 1.6.0
 Mapping tool for the MTA:SA map editor
 by FlokkZ
===============================================================================

Six functions for DM / race maps in one window. Place a marker, adjust it with
sliders, save the map. The scripts are written into your map automatically,
no Lua knowledge needed.

  JUMP       The car flies from a marker to a target you choose.
             Height, speed and even curves can be adjusted. A stop marker
             stops the car instead, a boost marker makes it faster.
  BACKWARDS  The marker shoots the car back to where it came from.
  TELEPORT   The marker moves the car to another place.
  SF         Slowbug fix. The marker brings the car back to a recorded
             flight path, and to the recorded rotation if you want.
  BLOW       Blows up cars that go through very differently than you did, for
             example forwards instead of backwards.
  WRITING    Puts text on the track: made of real objects or as glowing
             digital letters.


CONTENTS
  1. Requirements
  2. Installation
  3. Quick start
  4. Keys
  5. The window
  6. Jump
  7. Backwards
  8. Teleport
  9. SF (slowbug fix)
 10. Blow
 11. Writing
 12. Testing and saving
 13. Settings in the code
 14. Troubleshooting
 15. Uninstalling
 16. Updates
 17. Credits


-------------------------------------------------------------------------------
1. REQUIREMENTS
-------------------------------------------------------------------------------

  - MTA:SA 1.6 or newer (server and client)
  - The MTA map editor ([editor]) on your server
  - Access to the resources folder of that server

Players who play your finished map do NOT need this tool. Everything the map
needs is inside the map itself.


-------------------------------------------------------------------------------
2. INSTALLATION
-------------------------------------------------------------------------------

1. Copy the folder "FlokkZ_Toolkit_Pub" into the resources folder of your
   server:   server/mods/deathmatch/resources/

2. Type these three lines into the server console, or as admin into the
   console in the game (F8):

      refresh
      aclrequest allow FlokkZ_Toolkit_Pub all
      start FlokkZ_Toolkit_Pub

Done. A message starting with [Toolkit] appears in the chat.

The second line is needed only once. It allows the tool to write its scripts
into your maps when you save them, to look for updates on GitHub and to restart
itself after an update. The editor itself is not changed.

After a server restart, start the tool again with the third line. To start it
automatically with the server, add this line to mtaserver.conf:
      <resource src="FlokkZ_Toolkit_Pub" startup="1" protected="0" />

You used version 1.0.0 before? The file flokkz_toolkit.lua in editor_main and
its line in the meta.xml of editor_main are not needed anymore. You can remove
both.

-------------------------------------------------------------------------------
3. QUICK START
-------------------------------------------------------------------------------

Your first jump:
  1. Open the editor and a map.
  2. Aim at the spot where the jump should start and press J.
  3. Aim at the spot where the car should land and left click.
  4. The window opens. Set height and speed. The line in the map shows the
     flight path.
  5. Click "Done" and save the map.

Your first SF point:
  1. Start a test and drive the slowbug spot.
  2. Press Num 1 at the moment when your flight is perfect.
  3. Drive it again. Whoever hits the marker gets your flight path.


-------------------------------------------------------------------------------
4. KEYS
-------------------------------------------------------------------------------

In the editor:
  J                  Place a marker for the open main tab (Jump, SF, ...)
                     Aiming at an existing marker opens it instead
                     In the tab Writing: place the text box or open a text
  Ctrl + J           Open or close the window (/toolkit or /jumps opens it)
  Left click         Set the target (Jump and Teleport)
  Right click        Cancel choosing the target
  Hold Shift         Use the camera position, for points in the air
  Double click       Open a marker (click on the start marker)
  F                  Cursor on/off (default key of the editor)
  Del                Delete the selected or opened marker, or the tube you aim at

While driving in a test:
  Num 1              Place an SF point with your current flight path
  Num 2              Place a Blow marker that remembers how your car drives
  Num 3              Delete the last SF point or Blow marker placed this way


-------------------------------------------------------------------------------
5. THE WINDOW
-------------------------------------------------------------------------------

The main tabs at the top select the function. They also decide what J places.
Drag the title bar to move the window. Its height adapts to the open tab.
Ctrl + J opens it with the list, or with the first tab if there is no marker
yet. If you select a marker first, it opens with the settings of that marker.

Exclamation marks
  Point at the exclamation mark behind a setting and a small box explains what
  it does. The buttons explain themselves when you point at them.

Look of the marker
  Size, type (Arrow, Checkpoint, Corona, Cylinder, Ring), visibility and color.
  For Jump it is part of the tabs "Jump", "Stop" and "Boost", all other
  functions have the tab "Marker" for it.
  Invisible markers still work. The editor shows them with a white ring.
  Checkpoint and Cylinder trigger at ANY height, even on a track above them.
  Use a different type if tracks cross each other.

Target (Jump and Teleport)
  Type in coordinates or use - and +. You can also grab the target in the map
  with the mouse and move it.

Tab "List" (every function)
  Only an overview of all markers of this function in the map. The marker you
  clicked is highlighted.
  Lock       On = the marker is protected. It cannot be selected, moved or
             deleted by accident.
  Line       Shows or hides the flight path in the editor.
  Teleport   "Go" moves your camera to the marker.

Buttons at the bottom
  Done             Close the window. Changes apply immediately, there is
                   nothing to confirm.
  New target       Choose a completely new target (Jump and Teleport).
  Edit             Unlock a locked marker.
  Discard changes  Go back to the state before the last unlock. Only visible
                   if the marker has been locked and unlocked before.


-------------------------------------------------------------------------------
6. JUMP
-------------------------------------------------------------------------------

Tab "Jump"
  Flight
    Height       Peak of the flight above the higher end of the jump, in m.
    Speed        Top speed of the flight in km/h, the car never gets faster.
                 High jumps take longer instead. The text above the
                 height tells you if the jump floats, and which height or
                 speed makes it feel normal.
    Automatic    On = the speed results from height and gravity. This is the
                 normal, natural looking jump.
    Curve        Bends the flight path to the left (minus) or right (plus). The
                 car turns along with the curve. "Straight" sets it back to 0.
    Boost without jump
                 Only one push towards the target, no flight path. The car is
                 free right after it. Only the direction of the target matters.
  Landing
    Restore entry speed
                 The car gets back to the speed it had when it hit the marker.
    Fixed speed  The car gets to the speed you choose here. Example: enter
                 at 150 km/h, continue at 200 km/h after the jump. Only one of
                 the two landing options can be on.
                 Both start once the wheels are on the ground and build up
                 gradually, so there is no jerk. On ramps the car aligns with
                 the slope. Whoever brakes stays slower.
  Target         Coordinates of the landing, see chapter 5.
  Look of the start marker
                 Size, type, visibility and color, see chapter 5.

Tab "Stop"
  A stop marker has no target. The car stops as soon as it touches the marker,
  then it falls or drives on normally. This also ends a running jump.
  To place one: choose this tab, close the window (Ctrl+J), aim and press J.
  J keeps placing stop markers until you choose the tab "Jump" again.
  Hold         Seconds the car is held in place first, in the air as well.
               0 = only a short stop.
  Look of the stop marker
               Size, type, visibility and color, see chapter 5.

Tab "Boost"
  A boost marker makes the car faster as soon as it touches the marker. The
  driving direction stays the same, there is no target. This also ends a running
  jump. To place one: choose this tab, close the window (Ctrl+J), aim and press J.
  J keeps placing boost markers until you choose the tab "Jump" again.
  Speed        Everyone continues at this speed in km/h, no matter how slowly they
               enter. Cars that are already faster are not slowed down.
  Look of the boost marker
               Size, type, visibility and color, see chapter 5. With the type
               Cylinder or Checkpoint it can be a tube across the track, see
               chapter 10.

Jumps, stop markers and boost markers share the tab "List".

The flight is calculated from the real position of the car, so everyone lands
at the target. If a car hits something on the way, the jump ends and the car
flies on normally.


-------------------------------------------------------------------------------
7. BACKWARDS
-------------------------------------------------------------------------------

Tab "Push"
  Speed        Every car flies back at this speed in km/h, no matter how fast it
               entered.
  Same speed as on entry
               On = whoever enters at 100 km/h flies back at 100 km/h.

Markers from older maps that use a percentage keep working the way they were.
Set a speed to switch them to km/h.

The car does not turn around, it flies back facing the same way.

Tubes: with the type Cylinder or Checkpoint the marker turns into a tube across
the track, also on wallrides. Drag the orange dots to make it longer or shorter,
see chapter 10. "Tilted tube" in the tab "Marker" switches it off.


-------------------------------------------------------------------------------
8. TELEPORT
-------------------------------------------------------------------------------

Place the start with J, then set the target with a left click. The car faces
the direction you were looking in when you set the target.

Tab "Arrival"
  Facing               Direction of the car at the target in degrees.
                       0 = north, 90 = west.
  Face where the camera looks now
                       Takes over the direction of your camera.
  Keep facing direction
                       The car keeps facing the way it entered the marker.
  Speed                In percent of the entry speed. 0 = the car stands still.
  Delay                Seconds the car waits in the marker first. 0 = instant.
  Target               Coordinates of the target, see chapter 5.

If the target is far away, the car may wait there for up to one second until
the track around it is loaded. Otherwise it would fall through.


-------------------------------------------------------------------------------
9. SF (SLOWBUG FIX)
-------------------------------------------------------------------------------

Drive in a test and press Num 1. The tool records direction, slope, speed and
rotation of your car and places a marker just ahead of you. Everyone who hits
this marker is brought back to the recorded flight path, on every single hit.

J also places an SF point in the editor. It uses the direction of your camera
at 200 km/h.

Tab "Flight path"
  Correction   For cars that arrive too far left or right (in the air also too
               high or too low).
               100 = instantly on the exact flight path
               50  = half of the deviation is corrected within half a second
               0   = no correction
  Speed        Speed after the marker in km/h.
  Keep own speed
               Only the direction is corrected, everyone keeps their own speed.

Tab "Rotation"
  Correct rotation (turn velocity)
               Off by default. On = the rotation of the car is set as well.
  Strength     Left = as fast as recorded, further right = stronger.
               Far right = the car snaps into exactly the recorded rotation.

New points use the settings you changed last.

Tubes: with the type Cylinder or Checkpoint the marker turns into a tube across
the track, also on wallrides. Drag the orange dots to make it longer or shorter,
see chapter 10. "Tilted tube" in the tab "Marker" switches it off.
Inside a tube every car stays in its lane, only direction and speed are set.


-------------------------------------------------------------------------------
10. BLOW
-------------------------------------------------------------------------------

Drive the spot the way it is meant to be driven and press Num 2. The marker
remembers the rotation and the driving direction of your car. Whoever goes
through very differently explodes, for example forwards instead of backwards.
J also places a Blow marker in the editor, using the direction of your camera.

Tab "Detection"
  Rotation     How many degrees it may differ. 60 is a good start, 180 = the
               rotation does not matter.
  Check driving direction, too
               The driving direction may not differ more than this either.
  Check distance, too / Distance
               How many meters a car may be off your line. Does not count for
               tubes, there any lane is fine.
  Turn car around
               Swaps forwards and backwards.

Tubes: block a whole track
  Choose the type Cylinder or Checkpoint in the tab "Marker". It turns into a
  tube that lies across the track from edge to edge, also on wallrides. It
  triggers along its whole length, for as long as a car touches it. So landing
  the wrong way or spinning inside the tube counts, too.

  Change it directly in the map:
    Orange dots   Hold and drag to move one end in any direction. With Shift it
                  stays on the track.
    - and +       Thinner and thicker. Hold for more.
    Pencil        Click = open the menu, hold and drag = move the whole tube.
    Del           Delete the tube while aiming at one of these buttons.

  "Tilted tube" in the tab "Marker" switches back to a normal upright marker.
  With Line turned off in the list, dots and buttons are hidden, too.

In the quick test the chat tells you what the marker measured. This makes it
easy to find the right limit.


-------------------------------------------------------------------------------
11. WRITING
-------------------------------------------------------------------------------

Puts words, arrows or keys on the track, on walls or into the air.

Your first text:
  1. Open the tab "Writing" and type your text into the lines.
  2. Aim at the track and press J. A box with a preview appears.
  3. Drag the four corners to resize it, or the dot in the center to move it.
     With Shift it keeps its shape. It aligns with the surface below.
  4. Click "Insert", then save the map.

To change a text later, aim at it and press J while the tab "Writing" is open,
or click its name in the tab "List".

Tab "Text"
  Line 1 to 4  A to Z, 0 to 9, German umlauts and + - = * / ! ? . , : ' # % & ( ).
               Small letters become capital letters.
  Signs        Adds an arrow or a space key. You can type them, too:
               <  left    >  right    ^  up    _  down    []  space key
               The space key is a wide rectangle, a normal space stays a gap.
  Style        Bally writing = letters made of real objects (ID 3437). The map
                               needs no script for them.
               Digital       = glowing letters in your color. No objects, only the
                               small file text.lua in your map.
  Font         Standard, Round, Edgy or Italic, for both styles. As Bally writing
               Round needs the most objects and Edgy the fewest.
  Direction    Horizontal, Vertical (the whole word turned by 90 degrees) or
               Stacked (upright letters below each other).
  Box in the map
               Smaller, Bigger, Rectangle (exactly around the text) or Square.
  Insert       Puts the text into the map. For a text that is already in the map
               the button is called "Apply".
  Cancel       Removes only the box. A text already in the map stays as it was.
  Delete       Deletes the open text from the map.

Below the tabs you see how many objects the text needs.

Tab "Look"
  Rotation     Turns the box on the surface.
  Letter size fits the box
               Off = you set the height of the letters yourself in m.
  Thickness    How thick the strokes are.
  Glow, dark board, color
               Only for the style Digital.

Tab "List"
  All texts that were placed with this tab. "Go" also moves your camera there.


-------------------------------------------------------------------------------
11. TESTING AND SAVING
-------------------------------------------------------------------------------

The markers work in the quick test of the editor and in the full map test.
SF points placed during a full test work immediately, too. Save the map
afterwards in the editor so they are kept.

When you save the map, the toolkit writes these files into it and adds them to
its meta.xml. Only files that are needed are created:
    jump.lua
    backwards.lua
    boost.lua
    teleport.lua
    sf.lua
    blow.lua
    text.lua

  - The files are created again on every save. Do not edit them by hand, change
    the marker in the editor instead.
  - Delete the last marker of a function and its file is removed on saving.
  - If your map already has its own file with one of these names, it is left
    alone. The tool then uses a second name, for example jump_auto.lua.


-------------------------------------------------------------------------------
13. SETTINGS IN THE CODE
-------------------------------------------------------------------------------

Keys, default sizes and default colors are at the top of
FlokkZ_Toolkit_Pub/client.lua in the CONFIG table:

    KEY          Key for placing markers         ("j")
    DRIVE_KEY    Place an SF point while driving ("num_1")
    BLOW_KEY     Place a Blow marker while driving ("num_2")
    UNDO_KEY     Delete the last of these markers  ("num_3")
    *_COLOR      Default color as #RRGGBBAA
    *_SIZE       Default marker size

Restart the resource afterwards:  restart FlokkZ_Toolkit_Pub


-------------------------------------------------------------------------------
14. TROUBLESHOOTING
-------------------------------------------------------------------------------

J does nothing
  - Is FlokkZ_Toolkit_Pub running? Check with /toolkit.
  - You have to be in the editor, not in a test and not in a vehicle.
  - Another tool may use the same key. Change KEY in the CONFIG table.

The map contains no jump.lua, sf.lua, ...
  - Type   aclrequest allow FlokkZ_Toolkit_Pub all   as admin and save the map
    again.
  - The tool has to be running while you save.
  - Look for messages in the server console.

"One step is missing" (big notice on the screen)
  - Type the command from the notice, then save the map again. Until then a map
    test uses old values, for example an old target or speed.

A marker cannot be selected
  - It is locked. Double click it and choose "Edit", or turn off Lock in the
    list.

A marker triggers on the wrong track
  - Checkpoint and Cylinder work at any height. Use Corona, Ring or Arrow.

A car does not explode in a Blow marker
  - Save the map again, then test. The map uses the settings of the last save.
  - Another tool may prevent explosions, for example a TAS tool that warps you
    back instead.

Num 1 or Num 2 does nothing
  - Num Lock has to be on, and you have to be driving at least 10 km/h.


-------------------------------------------------------------------------------
15. UNINSTALLING
-------------------------------------------------------------------------------

Stop the tool, delete the folder FlokkZ_Toolkit_Pub and remove its line from
mtaserver.conf if you added one.

Maps you have already saved keep working.


-------------------------------------------------------------------------------
16. UPDATES
-------------------------------------------------------------------------------

The toolkit looks for a new version when it starts and once a day. If there is
one, a notice opens together with the window of the toolkit. It shows what is
new. "Later" hides it until you join again. Admins also see a message in the
chat. Install the new version as admin with:

      /toolkitupdate

In the server console type it without the slash. The toolkit downloads the new
files and restarts itself. Your markers stay in the map. If something goes
wrong with the download, nothing is changed.

Your own changes in the CONFIG table (chapter 13) are overwritten by an update,
so write them down first.

All versions:  https://github.com/FlokkZ/FlokkZ_Toolkit/releases


-------------------------------------------------------------------------------
17. CREDITS
-------------------------------------------------------------------------------

Idea, design and testing:  FlokkZ
SF (slowbug fix):          based on the idea of the original SF tool by krzy
Programming help:          Claude (AI assistant by Anthropic)

Font: Noto Sans by The Noto Project Authors, licensed under the SIL Open Font
License 1.1 (https://openfontlicense.org).
