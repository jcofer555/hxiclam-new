# hxiclam
This is an addon that acts as a tracker for clamming in FFXI; specifically developed for HorizonXI server. It is available for both Ashita v4 and Windower. Make sure you download the proper version from the releases.

The addon is more complete in the Ashita version due to originally being developed there and my familiarity with the platform. Both versions provide tracking of clamming results, during a session and your current bucket. Weights and prices can be adjusted in the appropriate settings for more accurate tracking.

All existing items in HorizonXI's clamming pool are included in the default settings, but if something is ever missing it can be added in the settings.

## Screenshots
### Ashita v4
![Clamming window](/Media/hxiclam_1.png?raw=true)

More screenshots, all commands and settings are in the [Ashita v4 README](/Ashita_v4/README.md).

### Windower
![Clamming window](/Media/hxiclam_windower_1.png?raw=true)

Commands and settings are in the [Windower README](/Windower/README.md).

## Questions
If you are having issues or have any questions you can try the [Wiki](https://github.com/jimmy58663/hxiclam/wiki "HXIClam WIki").
My contact info is listed in the Wiki also for anything that you still need help with.

## Ignored Chat Channels
To stop other players from griefing I have attempted to filter out chat channels that accept user input. Emotes are filtered too, since /em can be used to fake a clamming message. Known chat channels filtered:

| Channel | Send ID | Receive ID |
| --- | ---: | ---: |
| Say | 1 | 9 |
| Shout | 2 | 10 |
| Yell | 3 | 11 |
| Tell | 4 | 12 |
| Party | 5 | 13 |
| Linkshell | 6 | 14 |
| Emote | 7 | 15 |
| Command Error |  | 157 |
| Linkshell 2 | 213 | 214 |
| Unity | 211 | 212 |
| Assist JP | 219 | 220 |
| Assist EN | 221 | 222 |

If you find additional channels that are causing issues, whether you know the name or the mode, please [open an issue](https://github.com/jimmy58663/hxiclam/issues) with the details.
