# Model card: eyes-2

**What it does.** Takes small grey pictures of both eyes and the middle of the face, plus 18 numbers about the seat, and guesses where the person looks, in centimetres from the camera. About 495,000 learned numbers, 1.3 ms a picture on this Mac.

**What it is for.** Pointing on a Mac in the Look app, after a two-minute practice that fits it to one person. Not for judging attention, mood, health or identity, and not for watching people without their knowledge.

**Data.** MPIIFaceGaze: 37,667 photos of 15 people on their own laptops over many days (Zhang et al., CC BY-NC-SA 4.0). No photos are shipped.

**Test.** Fifteen rounds, each time leaving people out of training completely. The person then practises with 70 of their own photos, and is scored on the rest.

| Average miss | eyes-1 | eyes-2 |
|---|---|---|
| Same time as practice | 2.19 cm | 1.85 cm |
| Same time, bottom of the screen | 2.40 cm | 2.00 cm |
| Other days and seats | 3.54 cm | 2.62 cm |
| Practised in four seats, then a new one | not measured | 2.20 cm |

**Know before use.**
- People differ a lot: the best had a 1.6 cm miss on later days, the worst 4.6 cm.
- The test networks trained for 16 passes. The shipped one trained for 32 passes on all 15 people, so it has no left-out test of its own. In a trial on three people, 32 passes was 3 to 4% better than 16.
- Fifteen people cannot stand for everyone. Results by skin tone, eye shape, glasses, age or eye conditions were not measured.
- Non-commercial use only, because of the photos.
