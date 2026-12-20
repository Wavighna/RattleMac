# Mac development build 0.1.0

Test machine: Apple M5, 24 GB of unified memory, macOS 27.2. Rattle was an optimized arm64 build. Firefox 162.0.1 used a separate test profile with onboarding and the default browser check disabled.

## Launch to a local page

The median time from launching a new instance to a second animation frame callback reaching a local server was 435.0 ms for Rattle and 725.5 ms for Firefox. That is 40% less elapsed time for this particular workload.

| Pair | Rattle (ms) | Firefox (ms) |
| --- | ---: | ---: |
| 1 | 435.6 | 711.6 |
| 2 | 407.6 | 759.7 |
| 3 | 435.0 | 725.5 |
| 4 | 402.9 | 734.2 |
| 5 | 447.8 | 718.6 |

Both browsers opened a private window using macOS `open -n -W` with a unique localhost URL per launch. The test used 160 short paragraphs of HTML and no external resources. Two nested requestAnimationFrame callbacks triggered a fetch back to the loopback server. The clock started just before spawning the launch command and ended on receipt of that fetch. Each test instance closed before the next launch. The first pair warmed the caches and was excluded. The first browser alternated on every pair. [Raw times including warmup](launch.json) include the initial HTTP request and the callback.

This measures a warm launch plus a small page and the callback. It does not directly measure display presentation, JavaScript throughput, typical network loads, battery use or how either browser performs across the web. The browsers have different engines and features.

## Tab and playback checks

The included loopback test loaded 50 pages. At the default target it observed 46 sleeping tabs and four live WebKit views. A sleeping page requested its URL again. Simulated pressure reduced the live count to two. View counts do not measure total memory use across WebKit processes. One earlier stress run exceeded the 12-second page timeout on the 46th page. The repeat passed on the same build. The cause of that timeout remains unconfirmed.

The self-test verified a 2× playbackRate value on a video element and matched it to the controls. The highest settings have not been validated on streaming sites. Other checks covered JavaScript execution, form edit detection, local address suggestions, pinning, zoom, and creation of 50 blank tabs without live web views.
