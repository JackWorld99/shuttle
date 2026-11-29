# Changelog

Every release is published under [Releases](https://github.com/JackWorld99/shuttle/releases); an installed Shuttle checks for updates on its own.
Versions are the date plus a build number, e.g. `2026.11.21 (2289)`. Release pages carry the notes in both English and Chinese.

Shuttle is based on [LocalSend](https://github.com/localsend/localsend) 1.18.2; see its repository for LocalSend's own history.

| Build | Date | Changes |
|---|---|---|
| 2325 | 2026-11-29 | Pairing two computers: clicking Pair on one now pops up "X wants to pair with this computer" on the other, wherever it is, instead of waiting for someone there to click Pair too (impossible when that computer still had this one in My devices). It also works when only one direction gets through, such as a PC behind a phone's USB tethering; the computer that gets the request needs this version. With Tailscale on, a computer now finds your own devices on Tailscale by itself, so their address rarely has to be typed |
| 2324 | 2026-11-29 | "Enter its address" for one of your devices that isn't found on its own (long-press it on the phone, right-click it on the PC): type its Tailscale address or its address on your network once, and Shuttle connects there, checking that it really is that device, and remembers it. Helps for example when the two were paired at the office and one now goes online through a phone's USB tethering |
| 2323 | 2026-11-29 | One of your devices that got a new address (the router gave your PC another one overnight) shows up again even where it can't be discovered, such as on a PC that goes online through a phone's USB tethering: Shuttle looks for it in the network it was last seen in, once at start, after a network change and on Refresh, and remembers the new address. The PC now also notices when it switches networks |
| 2322 | 2026-11-28 | A transfer that lost its connection also goes on when the other device is now at a different address (for example the phone left the Wi-Fi and is reachable over Tailscale): it follows the device there within a second of finding it, instead of retrying the old address until "Continue sending" is offered. It stays encrypted, and the LAN is used when both work |
| 2321 | 2026-11-28 | After a Wi-Fi drop, a transfer picks up again much sooner once the connection is back (20–45 s in testing, it took up to 5 minutes): the phone notices right away that its Wi-Fi is back, tries again as soon as the network changes or the other device shows up, and your devices check on each other over the Wi-Fi every 20 s, also during a transfer. Pasting a very long text into "Send text" no longer freezes the sheet: it is shown as a card and still sent in full |
| 2317 | 2026-11-28 | Big transfers between two Shuttle devices are faster on a fast connection (cable, Wi-Fi 6): saving the part that could be continued after a dropped connection no longer pauses the transfer. The receiving device needs this version |
| 2316 | 2026-11-27 | Send queue: what you send to one of your devices while it is offline waits and goes out by itself once that device is back, also after a restart. Resume: a big file cut off halfway (Wi-Fi drop, app closed) continues where it stopped instead of starting over; both devices need this version. While reconnecting, the send page no longer shows 100 %; automatic retries no longer leave "not delivered" entries in the history |
| 2312 | 2026-11-26 | The small window in the corner no longer takes the keyboard when Shuttle is minimized on the taskbar (2307 still did). Canceling a send while the receiver answers stops it instead of starting the transfer; a very long text no longer freezes the window; error messages no longer contain the PIN; "Photo.JPG" keeps its ".JPG" when it is renamed to "Photo (2).JPG"; rustls 0.23.46 |
| 2307 | 2026-11-25 | New look on the phone and the computer: fewer words, livelier transfer and pairing pages, reworked light and dark themes. Smoother on Windows and when switching tabs on the phone. The small window in the corner no longer flashes, takes the keyboard or gets stuck; windows open with their content already drawn; the title bar follows the app's theme. A request that arrives while an older page is closing is no longer declined by mistake |
| 2306 | 2026-11-22 | Pairing by QR code no longer asks you to compare digits; two computers pair by typing each other's 6-digit code; the paired page can rename the device or remove one that isn't yours |
| 2305 | 2026-11-22 | Source code published; updates now come from this repository and are signed with a new key, so install this version once by hand (auto-update resumes afterwards). On the computer, new installs follow the system language; the Windows installer is in English and Chinese; the drop zone shows the name from "My devices"; clearer English wording |
| 2289 | 2026-11-21 | Only verified devices are auto-accepted; faster hashing before sending; media saved straight to the gallery on Android 10+; Android now uses a release signing key (uninstall the old build once); small UI fixes |
| 2283 | 2026-11-21 | "My devices" and pairing records no longer overwrite each other when changed at the same time |
| 2281 | 2026-11-20 | Shares ask before sending; settings recover from a backup and history no longer drops entries; safer pairing; optional start at sign-in |
| 2276 | 2026-11-20 | Update right from Settings → More after checking |
| 2275 | 2026-11-20 | Better detection of installed copies; pairing records note the method; diagnostics log on Windows |
| 2274 | 2026-11-18 | Updates no longer wait for another running Shuttle; a failed update reopens the old one |
| 2273 | 2026-11-18 | More reliable hand-over to the installer after the download |
| 2272 | 2026-11-18 | The version is shown in full; includes the macOS changes |
| 2268 | 2026-11-16 | Faster update downloads; the new version line shows the build number |
| 2267 | 2026-11-16 | First version that updates itself |
