# Overwatch app: build plan (draft)

Goal: a live voice in Patrick's AirPods that steers him to a waypoint in real time, in the dark, with Claude as the voice he can talk to.

## Install path (no Mac)
Recommended: Apple Developer Program ($99/yr) -> private GitHub repo -> GitHub Actions macOS runner builds the app -> uploads to TestFlight -> Patrick installs via the TestFlight app. Pending Patrick's choice.

## Stages
1. **Steering loop only** (Sources/Steering.swift, drafted). Background location + background audio, iOS voice speaks cues. Test at night.
2. **Claude layer.** Push-to-talk via AirPods tap (media remote command) -> on-device speech recognition -> Claude API with tools: get_position, list_landmarks, set_target, set_route -> spoken reply. Claude may also speak proactively (boundary, sunset).
3. **Property map.** Landmarks, boundary and hazards from the property map thread; boundary warning.

## Steering rules (stage 1 draft)
- Heading = GPS course while walking (phone in pocket, compass unreliable).
- Quiet while within 15 degrees of the target bearing; "bear left/right" from 15 to 45; "turn left/right, about N degrees" above 45; "turn around" above 135.
- Corrections no more often than every 6 seconds; "on course, N yards" about every 75 yards.
- Within 20 m: "Close, look around"; within 8 m: arrived. GPS worse than 25 m: "GPS is weak, hold your line".

## Open
- AirPods model (head tracking needs AirPods Pro / 3rd gen or newer).
- Directions style: "bear right" vs clock positions.
