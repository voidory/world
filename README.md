# World

A calm 3D construction game prototype in **Godot 4.6**, about interior and
exterior design. You travel between towns on one continuous island, find
clients, take commissions and trade. It starts in the Dutch Republic, c.
1650–1680, and teaches real design history as you play. So far: the island
and its terrain editing, the art direction (`lookdev/`), furnishing a room
(phase 1), renovating a whole house (phase 2), and a short career of
commissions and spec houses with taste that moves year by year (phase 3).
Towns on the island come next.

**To play it, see [DOWNLOAD.md](DOWNLOAD.md)**: Godot 4.6 and the project, with direct links and steps.

See [`docs/PLAN.md`](docs/PLAN.md) for the plan and the design decisions so far.

## Running it

1. Install Godot 4.6 (standard build, not .NET).
2. In the project manager, **Import** this folder (`project.godot`), then press **F5**.

F5 opens the region (`scenes/region.tscn`): you start on the Amel dike
south of Zijlmonde. The scene takes about 9 s to build, with no loading
screen yet.

| Input | Action |
| --- | --- |
| WASD / mouse | Move / look (third person) |
| Shift / Space | Sprint / jump |
| Q | Tools out or away, on land you own or a garden you've taken on (they go away when you leave it) |
| 1 · 2 · 3 · 4 | Dig · Raise · Level · Plant (also takes the tools out) |
| Left mouse / wheel | Work the ground / brush size |
| F | Study what's in the middle of the view: a canal-house front, a farm, a mill, a sluice, the weigh house... |
| Tab | The sketchbook: Work, Notes, Ledger, Map (click the map or a Pin button to pin a place; the compass shows the way) |
| F6 | Let an hour pass |
| F7 | Hold a season (spring, summer, autumn, winter) or let them come in turn (remembered) |
| H / F2 | Show the keys / the fuller screen (every card, always; remembered) |
| B | Buy the farmyard you're standing on |
| E | Talk to someone, board a barge or cart, go into Zijlmonde's town hall |
| F5 / F9 | Save / load |
| Esc | Release / capture mouse |

Walking, the screen is kept for the landscape: a place's name as you come
into it, the ground and its height against the sea when that changes, the
prompt beside the door or person it's about, and the purse when it changes.
The land card and the job come out with the tools; F2 brings back every card.

**Studying (F)** is the way to learn the region. Look at a building and
press F: the view is framed like a sketch, and a card names what you see
from the sourced data. On a canal house it lists the type, the gable, the
ornament, the windows and the door, with where each stands in fashion that
year, and dates the front by eye from the gable and the ornament
("built between about 1590 and 1640"). It says when the two disagree,
which means one was changed later. A neighbour then tells you the real
year. Windows are left out of the dating because owners changed them too
often. Everything new goes into the **sketchbook (Tab)**: the Notes page
lists each kind (gables, ornament, windows, doors, town houses, farms,
water works, buildings in town) with the date, the note, the source and
how sure it is, plus how many are still to find. The data is in
`data/study_1660.json`, which also holds the buildings' own notes: mill,
sluice, bridge, fluyt, church, tower, town hall, weigh house, warehouse,
hofje, gate.

**The day goes by** (`region_day.gd`): about 24 minutes a day, the night
four times faster. In summer the sun rises in the east-north-east and sets in the
west-north-west, and the light, sky and haze follow keyframes by the hour.
The afternoon is the painterly look as it was. Mist lies in the low ground
at dawn and burns off by mid-morning, and comes back thinly over the
meadows at dusk. It is height fog below where you stand, so from a dike
you look down into it while the towers stand clear. By night there are
stars, a little moonlight, and a candle in about one window in five. There
are no street lamps: Amsterdam lit its streets with Jan van der Heyden's
oil lamps only from 1669. The hour is saved with the region. A new game
starts at seven in the morning.

**The year turns** (`region_season.gd`): three game days to a season, a
year in twelve days (about three and a half hours of play), from a new
game in mid-April. F7 holds one season instead. The sun follows the date
at Amsterdam's latitude, in solar time as the town clocks kept it: noon at
14 degrees in December and 61 in June, days from about 8:15 to 15:45 in
midwinter and 3:45 to 20:15 at midsummer. Leaves come out in late April
and May, turn in October, and are gone by late November, leaving twigs;
reeds go straw-pale; winter light is weaker and greyer; mist is thickest
in autumn. From mid-December to mid-February it freezes, as most winters
did in the Little Ice Age: snow on the fields and roofs, and ice on the
ditches, canals and lakes (the sea and the Binnenzee stay open). The ice
bears you and you skate on it, faster and gliding; the barges are laid up
till the thaw; digging and planting wait. By day the ice fills with people
(`region_skaters.gd`): skaters bent forward with their hands behind their
backs, women in full skirts, push sledges driven with two poles, and now
and then a painted horse sleigh with its driver, as in the skating scenes
of Avercamp and Aert van der Neer. They follow the waterways and go home
at nightfall.

Studying counts for the career, without locking anything away:

- **Know a kind**: study every gable (or every farm, every window...)
  and word gets round: reputation +1, once per kind (`Career.learn`,
  `KNOW_A_KIND`).
- **Read the place first**: study a client's house or yard before you hand
  the work in, and a hand-in that earns reputation earns 1 more
  (`Career.finish_commission`, `READ_THE_PLACE`). The study card says when
  you're looking at a client's place.
- **Live fashion in build mode**: for a gable, window or ornament you've
  studied, the catalogue says where it stands in that client's district
  that year (what the judge uses: "here in 1667, going out"). For one you
  haven't, it shows the catalogue's general word and a "?".

The town board is inside **Zijlmonde's town hall**, on the Dam facing the
harbour: walk up to its doors and press **E**. Commissions and spec houses
start from there, come back to the board when done, and **Out into
Zijlmonde** puts you back on the Dam where you went in.

The first prototype, a generated island to walk and dig, is still
`scenes/main.tscn` (open it in the editor and press F6); its keys add
**4** (build) and **T / R** (next building, rotate).

On the island, trees and grass clear wherever you dig or build. A navigation mesh for future
NPCs re-bakes in the background after each edit: to see it, turn on
**Debug > Visible Navigation** in the editor before running.

Walls you dig or raise are capped at 40°, so you can always walk back out
(the player handles 45°). Deeper holes therefore have to be wider; the HUD says
so when you hit the limit. NPCs' navmesh climbs only 35°, so deep trenches still
stop them while shallow ditches don't. Ground that's already steeper than 40°
can't be cut into. Building pads are exempt: foundations act as retaining walls.

The world is a 1 km island generated from a seed (see *The world* below): you
start on low meadow in the south; peaks, lakes, forest and heath are all walkable.
The HUD shows the biome and height under you.

Digging gives **soil** (m³), and raising or filling ground spends it. Flatten
levels to the height where you started the stroke. Buildings cost **stone** and
level the ground under them. The obelisk sits in a protected zone on the
island's most prominent peak, so you can't dig or build there.

## The build-mode prototype

`scenes/prototype.tscn` runs the core loop on its own, apart from the island:
the widow Corsten's voorhuis on the Herengracht in 1663, cut open as a
diorama, to furnish from the 1660 catalogue and show to her. Open the scene
and press **F6**.

| Input | Action |
| --- | --- |
| Right mouse drag / Q · E | Orbit (walls facing you drop to the sills) |
| Middle mouse drag / WASD | Pan (the view goes the way you drag; `grab_pan` on the camera drags the house instead) |
| Mouse wheel | Zoom |
| Click a catalogue card | Take that piece in hand |
| Left mouse | Place the piece in hand / select a placed piece |
| R / Shift + wheel | Turn the piece (quarter turns on the grid, 15° free) |
| G | Grid or free placement |
| M / X | Move / sell back the selected piece |
| Esc | Put the piece back / deselect |

Grid mode snaps to 25 cm; free mode follows the mouse, and pieces brought
near a wall back up against it and face the room. Pictures hang on walls
or the chimney breast, porcelain and jugs go on tables and cupboards,
carpets on tables, cushions on seats. Only what can't physically be done
is refused (into a wall, through another piece). What the period simply
didn't do is allowed with advice: a carpet on the floor, a cupboard
before a window, a table in a doorway. The preview turns amber, the style
note says why, and the client remarks on it and likes the room a little
less. Otherwise the style note teaches the history of the piece in hand.

**Invite the widow** to hear what she thinks: she reacts in her own words
to what she sees (carpet, porcelain, pictures, chairs left adrift, a blocked
way through), and pays a fee and reputation by how pleased she is. The
rules are in `scripts/proto/judge.gd`; the taste she judges by is in
`data/clients_1660.json`, the pieces in `data/catalogue_1660.json`.

```
scripts/proto/   RoomSpec, RoomState (placement rules), Catalogue, Judge,
                 HouseBuilder (shell + section cut), DioramaCamera, Placer,
                 FurnitureView, BuildUI, prototype.gd (wires them together)
tools/props/     the furniture, modelled in Blender from Python (propkit.py
                 helpers, pieces.py one documented function per piece)
assets/props/    the exported .glb files, loaded by scripts/props/prop_library.gd
```

Rebuild props with Blender 4.x (needs numpy for the glTF exporter):

```bash
blender -b -P tools/props/build.py -- kussenkast tafel_bolpoten   # or no names for all
xvfb-run -a godot --path . -s tools/prop_preview.gd -- /tmp/out kussenkast+kastgarnituur
xvfb-run -a godot --path . -s tools/proto_shot.gd -- /tmp/out ui -24.5
```

## Renovation (phase 2)

`scenes/renovation.tscn` is the next step of the loop: Hendrick Jansz Mol, a
(fictional) grain merchant, has bought a house of c. 1600 on the Oude Kade
in Zijlmonde (a fictional port modelled on Amsterdam) and wants it brought
up to 1663. The whole house is worked on,
storey by storey, cut open as a diorama, or seen whole from the street.

| Input | Action |
| --- | --- |
| Tabs (top bar) | Walls, Windows & doors, Finishes, Rooms, Fixtures, Facade, Furnish |
| PageUp / PageDown, ▲ ▼ | Storey up / down |
| F, Outside | The house from the street (the Facade tab goes there too) |
| P, Plan | The period plan on the floor, on or off |
| Drag (Walls) | Build a partition along the grid; Shift-drag takes one down; B brick/timber |
| Click (other tabs) | Put the picked opening, finish, use or fixture there, or select what is there |
| R / Delete · X | Turn a fixture / take out what is selected |
| Ctrl+Z, Undo | Undo the last change to the building |

Walls go anywhere on the grid. The faint **period plan** shows how houses of
the 1660s were usually laid out (side room and narrowed voorhuis at the
front, kitchen behind, best room upstairs over the street): a guide to
follow or to break on purpose. **Invite** the merchant and he judges the
house: his wishes, daylight and heat in the rooms people live in, whether
every room can be reached, how fashionable the front is. Breaking the norm
costs only when it defeats its purpose (a dark or unreachable living room,
a best room without a fire); otherwise it draws a remark. The same holds
while building: an inside door in the street wall, a front door between
rooms, a hoist door below the attic or a hearth in front of a window are
allowed, shown amber with the period's word against them. The catalogue
strip shows each choice as built (`tools/kit_icons.gd` renders them), and
a fixture in hand shows its own model where it would stand. Furniture comes
from the same purse as the building works. **Furnish** a rectangular room
by clicking it, then place from the 1660 catalogue with the phase 1 rules.

```
scripts/house/   HouseData (storeys, walls, openings, fixtures, rooms, rules),
                 HouseView (builds it: section cuts, gables, fixture models),
                 RenovationState (costs, ledger, undo), RenovationTools,
                 RenovationUI, RenovationJudge, renovation.gd (wires them)
data/            building_1660.json (openings, gables, finishes, fixtures,
                 uses, period plan, each with a sourced note),
                 houses/oude_huis_1600.json (the merchant's house)
tools/props/     fixtures.py: fireplaces, kitchen hearth, box bed, front doors,
                 gable ornaments
```

```bash
xvfb-run -a godot --path . -s tools/house_shot.gd -- /tmp/out -24.5            # outside + each storey
xvfb-run -a godot --path . -s tools/house_shot.gd -- /tmp/out -24.5 ui         # the interface and the visit
xvfb-run -a godot --path . -s tools/house_shot.gd -- /tmp/out -24.5 period     # renovated, fixtures close up
xvfb-run -a godot --path . -s tools/house_shot.gd -- /tmp/out -24.5 facade     # the new front
xvfb-run -a godot --path . -s tools/house_shot.gd -- /tmp/out -24.5 furnish    # a renovated room furnished
```

## Career (phase 3)

`scenes/town_board.tscn` ties the jobs into a short career. The board shows
the year, the purse and reputation, what is talked of in each district,
the commissions on offer, houses for sale, and the book of past work.
Choosing a job opens its scene; finishing it comes back to the board.

- **Places** are fictional, modelled on real ones: Zijlmonde on Amsterdam
  (the Herenwal on the Herengracht, the Oude Kade on the old centre, De
  Tuinen on the Jordaan) and Spaarnhem on Haarlem. `data/taste_1660.json`
  says what each is modelled on.
- **Taste** follows the documented timeline of 1660–1680: each gable,
  window, fireplace, finish and decoration has a curve of how fashionable
  it was, year by year, with its source. Districts lag the leading edge
  (the Herenwal none, De Tuinen about six years). Selling a house ahead of
  a district's taste nudges it a little along the curve, capped, and never
  past what the sources support. Each finished job moves the year on two.
- **Spec houses** are bought on credit (4% a year from a fictional lender;
  the rate is flagged to check), renovated within the lender's allowance,
  and sold unfurnished: staging is a modern practice. Buyers of the
  district walk through, react in their own words and offer what their
  means and the house's appeal allow. Sell, or wait a season for other
  buyers while the interest runs. Prices are game-scaled, not historical.
- **Commissions** pay into the same purse and reputation; the better
  districts want a reputation before they will deal.

The scenes still run on their own (`prototype.tscn`, `renovation.tscn`) as
single commissions. The career saves to `user://career.json`.

```
scripts/career/  Taste (the timeline, districts, nudges), Market (listings,
                 buyers, offers), Career (state, jobs, saving), TownBoard
data/            taste_1660.json, market_1660.json,
                 houses/huisje_1620.json (a craftsman's house, with its own
                 usual plan)
```

```bash
xvfb-run -a godot --path . -s tools/career_shot.gd -- /tmp/out    # a viewing and the board
```

## The region map

The first region, the place the towns and the career will move to, is
planned as a flat map before any 3D: `data/region_holland.json` (names,
zones, farm types, sources) and `scripts/region/region_layout.gd`
(`RegionLayout`, deterministic for a seed, about 5 s). The world is one
continuous 16 × 16 km map. Its north half is the Dutch side, a fictional
slice of Holland modelled on the real one from the dunes to the sandy
Gooi; a great river (the Breede) runs across the middle; the south half
is Brabant and Flanders, only sketched for now (the river and its land,
the 1648 border, Werpen on its estuary), to be built in a later milestone.
On the Dutch side:

- **West to east**: beach and dunes; the old dune ridges with Spaarnhem;
  the Grootmeer and the peat; Zijlmonde where the Amel is dammed at the
  inland sea (the Binnenzee, along the north edge); the drained Wijde;
  the winding Lecht with its country houses; heath, woods and village
  greens on the sand.
- **Field patterns** from the sources: peat let out in strips of 103–115 m
  by up to 1250 m at right angles to the streams; the drained lake ruled
  into 925 m blocks of five 185 m plots.
- **Farms** of the type each zone had: Holland long houses on the peat,
  stolps in the drained lake, levee farms and country houses on the
  river, hall houses on the sand, cottages on the coast.
- **Seven unlock zones** (the seventh, the south, comes later), opened by reputation and a route (the trekvaart
  barge to Spaarnhem, the ring-dike road into the Wijde, and so on).

Render the map with
`xvfb-run -a godot --path . -s tools/region_map.gd -- out.png [seed]`;
the current one is `docs/region/region_map.png`.

### Walking the region

`scenes/region.tscn` is the region in 3D, walkable end to end (open it and
press **F6**). You start on the Amel dike just south of Zijlmonde, in the
start zone; the HUD names the nearest place, the zone, the ground and its
height above sea level. Zones are not locked yet.

The ground is made at 1 m from the layout, 32 m at a time as you walk
(`RegionGround`, about 4 ms a chunk), and only near you; the rest of the
16 km is a coarse far view from the same plan, so the water and land
run to the horizon. What the 1 m ground adds to the 16 m plan:

- **Channels** cut to their width from their lines (the Amel 48 m, the
  canals 22 m, the side streams 12 m), with sloping banks, and quays in
  Zijlmonde's canals: a long medieval core of streets and burgwallen
  along the Amel, the planned canal ring outside it.
- **The port**: houses and warehouses along the sea dike, backing onto
  the harbour; a palisade of piles out in the water with openings, and
  fluyts moored inside it and lying out in the roads; the weigh house on
  the Dam; warehouses by the Dam, in the old core and on the outer
  canal; almshouse courts (hofjes) in both towns.
- **Ditches** along both long edges of every peat strip and drained plot,
  and down the middle of the wide peat strips.
- **Dikes** with a road on the crest: low kades along the Amel and round
  the Wijde, the higher Binnenzee and river dikes. Roads, towpaths and
  sand tracks. Where a road meets a farm ditch it crosses on a dam; over
  the canals, streams and moats it crosses on a bridge, the water running
  on underneath; where a dike crosses a channel, or a channel at boezem
  level runs out into the Binnenzee, there's a sluice.
- **Water levels**, so the polders hang together: the sea and the
  Binnenzee at 0 m; the boezem (the Amel, the Spaar, the canals and the
  lakes, the waters the mills pump into) at −0.6 m; the ditches about half
  a metre below their fields, so below the boezem; the peat fields just
  above it at about −0.3 m and the drained Wijde at −4.2 m; the Lecht and
  the great river higher, behind their dikes. Approximately right for
  Rijnland and Amstelland in the 17th century, not measured.
- **Ground kinds** and their colours: peat meadow, sea clay, drained clay,
  dunes and dune valleys, the old ridges, heath, woods, open fields, reed
  at the water's edge, dike grass, roads, quays, town ground.

What stands on it (`RegionSites`, `RegionModels`, `RegionProps`):

- **Farms** of each landscape's type, on yards raised 40 cm over their
  ditches: long-house farms along the Amel, stolps in the drained lake,
  river farms, hall houses round the sand villages' greens, small farms
  on the old ridges, country houses along the Lecht, fishermen's cottages.
- **Mills** on the Wijde's ring and by Middelwijde, sails turning; a church
  in every village, houses along the village roads.
- **Zijlmonde** walled: an earth rampart inside the moat, gatehouses where
  the roads come in, two church towers, and built in blocks from a plan
  (`RegionLayout.town_plans`): canal rings with brick quay walls and limes,
  ring streets between them, straight cross streets out from the Dam
  bridging the canals; along each canal and street a terrace of deep,
  narrow houses wall to wall, each with a walled garden behind out to the
  middle of the block; houses along the cross streets too, between the
  terraces' corners; the Amel between quays lined with houses. Spaarnhem
  the same, an older round town of ring streets and lanes round its
  market, the Spaar between quays. Seen from the start, a kilometre
  off, it's a roofline with its towers over the polder, as it should be.
- **Pollard willows** beside the farmyards, down the ditches behind them
  and along the roads near farms.
- **Trees**: a few elms and oaks behind each farm, rows along the roads
  on the higher ground (the ridges, the levee, the sand), lone trees
  scattered by landscape (thick on the Lecht's levee, a few firs on the
  heath, almost none on the peat and the clay), and woods on the sand
  and the dune edge.

**Distant views.** Everything is drawn from the start, in 512 m batches
that each fade out at a range fitted to their size: willows at 1.8 km,
trees at 2.5–3 km, houses at 5–6 km; mills, churches, gates and towers
never, so the skyline of a town or a mill on the ring dike shows from
anywhere it should. A wood far off is a few low canopy masses; within
about 500 m they give way to single trees. Only near things collide:
buildings in 128 m cells round you, landmarks everywhere; trees don't.

**Land and works** (`RegionPlots`). Six farmyards near the start are for
sale, about 0.4 ha each for ƒ 100, marked with ochre ribbons. Stand on
one and press **B** to buy it (from the career's purse). On land you own
you can dig, raise and level (**1 · 2 · 3**, click to work, wheel for the
brush): labour is paid by the cubic metre moved, dug soil goes on your
heap, and raising past the heap buys soil in. You can't change the ground
anywhere else, nor under the farmhouse. **F5** saves the land, the heap
and the digging (with the career), **F9** loads; the last save is picked
up on start. The prices are game values sized to the purse, under `works`
in `data/region_holland.json`.

**Zones and travel** (`RegionZones`, `RegionTravel`). Only the start zone
is open at first. Each other zone has a contact, someone living in a zone
you can already reach (a timber merchant in Zijlmonde for Spaarnhem, the
Wijde's dike-reeve at Ameldorp, a fish buyer at Spaarnhem for the coast,
and so on; fictional people, in the data). Once your reputation reaches
the zone's number, find them at their door and press **E**: they
introduce you, and the zone opens. Its farmyards go up for sale, and its
barge or cart will take you in. A trekschuit runs on the Trekvaart from
Zijlmonde to Spaarnhem, a barge along the Binnenzee to Lechtsluis, and
carts go over the Wijde's ring dike, through the dunes and onto the sand.
Walk to a stop, **E** to board and pay the fare (a few stuivers), and
you're set down at the far end. A closed zone can still be walked into;
nothing there is for sale to you, and the boats and carts won't take you.
The opened zones save with the land.

**Work in the region** (`RegionWork`, `RegionGarden`,
`data/gardens_1660.json`). Clients out in the country want their yards
and gardens made. Seven so far, fictional people. Three are open from the
start: Trijntje Gerrits, who keeps the inn at Ameldorp, wants limes along
the front, a hedge behind and kitchen beds; Jan Pietersz Visser, a
fisherman in Ameldorp, wants pollard willows for his own withies and two
kitchen beds; and Dirck Claesz Root, a dairy farmer near Ameldorp, wants
his yard raised and ditched, an orchard and a hay barrack. Then Neeltje
Cornelis's orchard behind her farm (reputation 3), Willem Pauw's
symmetrical brewer's garden with box edging, a path and a statue on the
sand by Spaarnhem (10), Maritgen Jans's trees, orchard, kitchen beds and
bridge round her stolp in the drained Wijde (15), and Hendrick
Verbrugge's garden in the new classical manner round his country house on
the Lecht: water all round, an avenue to the door, box-edged beds, an
orchard, a pavilion by the water, and everything answering across the
middle (20). Jobs never sit on a town house or a contact's door, and stand
at least 100 m apart.
They're on the town board's list, and stand at their doors: **E** there
takes the job. A teal ribbon marks the ground you may work. The works
(dig, raise, level) and the pieces are paid from the client's budget, and
past it from your purse. **4** plants and lays out: **T** for the next
piece, **R** to turn it, click to place; trees, hedges and paths go in a
line, from one click to the next; **X** takes a piece up. The HUD's job
card shows the budget left and how each thing asked for stands. Hand it
in at the door with **E**: the client checks each goal off the ground and
the garden (the yard's height, water along the edges, what's planted
where, how it mirrors across the house's axis) and pays a fee and
reputation by how pleased they are. In the polders, ground dug below the
ditches' level fills with water, so a new ditch, moat or pond holds it.

**Garden taste by year.** The two gentlemen, the refiner and the brewer,
follow fashion; the farmers don't. For them the judge also reads which
features the garden shows (water round the house, an avenue, symmetry,
box-edged beds, broderie, a pavilion, a statue, an orchard, a hay barrack)
and how each stands in their district's taste year (the refiner's is the
real year; the brewer's lags Spaarnhem's three years), on curves in the
data. That moves their satisfaction up to 0.15 either way, and they say
what struck them. The job card names what's in fashion that year. The
anchors are dated: box parterres at court, at Honselaarsdijk, from the
1630s; broderie on a rich man's Vecht estate by the 1670s (Vijverhof's
four beds); broderie general by the later 1680s (Het Loo). So a broderie
bed in 1663 strikes the refiner as "for princes" (−0.07 on its own) and
by 1685 as the latest thing (+0.15). The curves' shapes between the
anchors are my reading, and the data says so. The broderie bed (6 × 9 m of
box scrolls on red and dark gravel) is the thirteenth piece.

The pieces' notes and the briefs rest on sources listed in the data
(Rembrandt's drawing of a long-house farm with its hay barrack, c. 1652;
Huygens's Hofwijck; Vijverhof and the Vecht country places; Elswout),
and say where they're my reading instead. Prices, budgets and fees are game
values.

Known limits of this step: only the Binnenzee barge passes a lock (the buildings, trees, bridges and sluices are now from the Blender kit, `tools/region_kit`,
see `lookdev/README.md`; stand-ins past 600 m); the harbour's ships lie still (nothing in the region moves yet but the barges, carts and sails); barges
and carts wait wherever you call them, with no timetable; the trees are one model per kind, and woods have no
undergrowth or edges; pieces can't be moved, only taken up; grass
tufts grow through beds and paths; a village client's ground runs up to
the neighbours' houses, which pieces don't avoid; the town board is a
panel over the region (no rebuild), but loading a save still rebuilds it
with no loading screen; and the scene takes about 9 s to build (5 s of it
the layout, to be cached). `tools/region_shot.gd`
renders it from given viewpoints. `docs/region/region_3d.jpg` is the
ground alone; `docs/region/start_zone.jpg` is the start zone built: a
farmyard for sale, a polder mill, Ameldorp, Zijlmonde from the start, the
town from the air, and a street in it; `docs/region/zones_travel.jpg` is
a contact at his door, the trekschuit's stop (closed to you yet) and the
cart at Ameldorp. `docs/region/distant_views.jpg` is firs on the heath with
the woods beyond, the Lecht's levee, trees in the river basin with a
wood on the horizon, and the basin from the air. `docs/region/region_work.jpg` is
Zijlmonde's town hall on the Dam, the farmer's yard done (from the air,
and along the new ditch, with the job card), and the grass on the levee.
`docs/region/garden_taste.jpg` is the refiner's garden in 1679 (avenue,
box edging and broderie beds, with the job card saying what's in
fashion), two broderie beds from above, the town board opened over the
region, and the fisherman's house in Ameldorp.

## Interface

Every screen (furnishing, renovation, the town board, the island HUD) uses
one panel style, `scripts/ui/game_ui.gd`, the same in every town and period:

- **Type**: Instrument Sans (`assets/fonts/`, SIL Open Font License, see
  `assets/fonts/OFL.txt`).
- **Tone**: panels are near-white with dark text, and turn dark with light
  text when the scene behind them is dark (a 96-pixel render of the scene
  a few times a second; the town board, with no 3D scene, says its own).
- **Colour**: one teal accent for headings, prices and the main button;
  green, amber and red only for states, always with a mark: ✓ fine, !
  allowed but unusual, ✕ not possible.
- **Folding**: click a panel's title to fold it down to that title; the
  game remembers it for the session.
- **Scale**: laid out for 1280×720 and scaled to the window (1.25× at the
  default 1600×900, 1.5× at 1080p).

House pictures on the town board come from `tools/house_icons.gd`; catalogue
pictures from `tools/prop_icons.gd` and `tools/kit_icons.gd`.

## Tests

```bash
godot --headless --path . --import          # first time: builds the class cache
godot --headless --path . -s tests/run_tests.gd
```

The tests check soil accounting, dig/raise limits, flattening, protected zones,
seamless chunk borders, collision following edits, the 40° wall limit (and
walking out of a pit), vegetation clearing and
regrowing, the world generator (land, rivers, lakes, biomes, spawn),
chunk streaming (load/unload, edits surviving it, teleports), navmesh chunks joining up and following edits (trenches cut paths,
buildings are carved out), building placement and locking, and a full
save/load round trip. For the build-mode prototype they check the catalogue
data, the placement rules (walls, doors, windows, the hearth, hosts,
budget), the judge (a careful room pleases the widow more than a careless
one) and the placer's snapping. `tests/proto_smoke.gd` runs the whole
prototype scene headless (place, invite, hand over). For the renovation they
check the house data and its rules (walls, openings, fixtures, stairs,
rooms), the builder (every storey, the cut, gable outlines, fixture models),
costs and undo, the judge (the old house leaves the merchant cold, a
period renovation within budget delights him) and turning a house room into
a room to furnish; `tests/renovation_smoke.gd` drives the renovation scene
through the tools, the visit and furnishing. For the career they check the
taste curves, district lag and nudges, the judges reading the timeline,
listings, buyers and offers, credit and interest, selling, commissions and
saving; `tests/career_smoke.gd` plays the loop through the board and the
renovation scene (buy, work, view, wait, sell, then a commission). For the
region they check the layout (bands, towns, rivers, field sizes, farms,
zones) and the 1 m ground (water in the Amel over a deep bed, dikes above
the fields, ditches below the boezem, the drained lake, the sea level,
the town dry, chunks the same every time and quick, the whole map on a
terrain without making it all) and what stands on it (farms of each type
on flat raised yards, a mill per site, bridges with water under them,
sluices, willows, Zijlmonde's gates, towers, rampart and houses);
`tests/region_smoke.gd` loads the region scene, walks, finds the farms
and mills round the start, buys a farmyard, digs and raises on it and
pays for it (and can't before buying, or under the house), saves and
loads, is refused the trekschuit to closed Spaarnhem, is introduced by
its contact, rides there and is set down, and streams. CI runs all five on every push.

`tests/screenshot.gd` renders the scene to PNG (needs a display or `xvfb-run`).

## The world

```bash
godot --headless --path . -s tools/generate_world.gd -- --seed 2027 --size 1025
```

This writes `world/world_data.res` (heights, biomes, drainage, water levels, spawn,
landmarks) and `world/preview.png` (a shaded map) in about 4 s. The main scene
loads the resource; a new seed is a new island. The pipeline
(`tools/world_generator.gd`):

1. **Shape**: warped noise coastline, rolling hills, ridged mountains masked
   towards the interior, and a shallow shelf so coasts get beaches.
2. **Hydrology** on a 4 m grid: priority-flood finds lakes and drainage,
   implicit stream-power erosion carves valleys, then thermal erosion
   relaxes slopes past 38°. Only the carving is added back at 1 m, so detail
   survives. Lakes keep their beds and get a flat water surface at their spill
   height, spread over the 1 m ground so shores follow its contours.
3. **Rivers**: wherever the catchment passes 6000 m², the drainage path is
   smoothed and cut as a channel (2.5–14 m wide, deeper downstream) with a
   water surface that only falls downstream. Banks are kept walkable.
4. **Biomes** from height, slope, wetness and river flow: beach, meadow,
   forest, heath, wetland, rock, alpine, lake, river. Vegetation density follows them.
5. **Spawn** on flat, low meadow towards the south; **landmarks** at the most
   prominent peaks.

Treat the output as a draft. Edits in the editor or a hand-sculpted heightmap
can replace stages later; the game only reads `WorldData`.

**Streaming**: only chunks within 220 m of the player exist (about 170 of
1024). One chunk is built per frame as you move, nearest first, plus the
chunk under the player immediately (so teleports and save loads always have
ground). Plants follow loaded chunks; the navmesh covers only the nearest 96 m.

## Layout

```
scenes/            region.tscn (the region, the main scene), main.tscn (the first island), player.tscn
scripts/terrain/   TerrainWorld (heights, edits, soil, save data), TerrainChunk (mesh + collision),
                   TerrainSource and its kinds (NoiseSource, WorldDataSource)
scripts/region/    RegionLayout (the 16 m plan), RegionGround (1 m ground from it),
                   RegionFar (the far view), region_world, region_hud
scripts/player/    Player (third-person controller)
scripts/tools/     ToolController (aiming, dig/raise/flatten/build)
scripts/building/  BuildingPlacer (catalogue, validity, levelling, footprint locks)
scripts/economy/   Inventory
scripts/save/      SaveSystem (stores only what changed)
tools/             WorldGenerator + generate_world.gd (offline world generation)
world/             generated world_data.res and preview.png
scripts/world/     WorldData (the generated world), main, ProtectedZone, InputSetup (default key bindings),
                   Vegetation (grass/trees per chunk), TerrainNavigation (navmesh per chunk)
scripts/ui/        GameUI (shared panel style, folding cards, tone that follows the scene), HUD
tests/             headless test suite, screenshot tool
```

## How the terrain works

One global height grid (1 m spacing), split into 32 m chunks. Each chunk has an
`ArrayMesh` and a `HeightMapShape3D`. Heights come in two layers:

- **base**: from a `TerrainSource`, made one chunk at a time when first
  needed and dropped again when far away, so the grid can be far bigger
  than memory (the region's 16 km is 256 million vertices). The island's
  source is its `WorldData`; the region's is `RegionGround`; without
  either, a small noise island for tests.
- **delta**: the player's edits, kept per chunk only where something was
  edited. Only those chunks are saved.

Every edit goes through one place (`TerrainWorld._commit`). That function clamps
to the dig and raise limits, scales the fill to the soil the player can afford,
and rebuilds only the chunks it touched. It then emits `chunk_changed`, which
vegetation and navigation listen to; building footprint locks emit it too.

- **Vegetation** is derived, never saved: each chunk has a fixed, seeded list
  of candidate spots, and a plant shows only where the ground is unedited, not
  under a building, above the waterline, out of lakes and not too steep, with
a density set by the biome. Trees get trunk
  colliders.
- **Navigation** has one `NavigationRegion3D` per chunk. Each bakes from its own
  terrain plus a margin of its neighbours', clipped to the chunk
  (`filter_baking_aabb` + `border_size`), so chunk navmeshes meet edge to edge.
  Buildings and trunks are projected obstructions. A changed chunk re-bakes
  asynchronously after 0.4 s of quiet, so a held brush doesn't queue a bake
  every frame.
