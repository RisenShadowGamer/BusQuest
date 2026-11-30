// Distance selector block, reused for each mode that has distance (stage 4).
function bbpBusPicker(where) {
  return `      <div class="bbp-card bbp-tourbus" ng-if="s.tourBus && s.tourBus.list.length">
        <div class="bbp-tourbus-top" ng-click="ui.tbOpen_${where} = !ui.tbOpen_${where}">
          <span>🚌 ${where === 'settings' ? 'Your bus' : 'Tour bus'}: <b>{{tourBusName()}}</b></span><span class="bbp-chev">{{ui.tbOpen_${where} ? '▾' : '›'}}</span>
        </div>
        <div class="bbp-warn small" ng-if="s.tourBus.note">{{s.tourBus.note}} — tours use {{s.tourBus.normal}}.</div>
        <div ng-if="ui.tbOpen_${where}">
          <div class="bbp-pick" ng-class="{sel: !s.tourBus.selected}" ng-click="luaRefresh('setTourBus(&quot;&quot;)')"><b>Normal BeamNG bus</b><small> · {{s.tourBus.normal}} (stock, comes with BeamNG)</small></div>
          <div ng-repeat="b in s.tourBus.list">
            <div class="bbp-pick" ng-class="{sel: b.selected}" ng-click="luaRefresh('setTourBus(' + q(b.id) + ')')">
              <b>{{b.name}}</b><small> · {{b.category}}</small>
              <div class="small" ng-class="b.installed ? 'good' : 'bad'">{{b.installed ? '✓ installed (' + b.model + ', ' + b.how + ')' : 'Optional bus not installed'}}</div>
            </div>
            <div class="bbp-tb-detail" ng-if="b.selected">
              <div ng-if="b.installed && b.configs.length">
                <div class="bbp-sub">Configuration</div>
                <div class="bbp-chips">
                  <div class="bbp-chip" ng-class="{sel: !s.tourBus.config}" ng-click="luaRefresh('setTourBusConfig(&quot;&quot;)')">Default</div>
                  <div class="bbp-chip" ng-repeat="c in b.configs" ng-class="{sel: s.tourBus.config==c.key}" ng-click="luaRefresh('setTourBusConfig(' + q(c.key) + ')')">{{c.name}}</div>
                </div>
              </div>
              <div class="bbp-sub">Use it for</div>
              <div class="bbp-chips">
                <div class="bbp-chip" ng-class="{sel: !s.tourBus.all}" ng-click="set(&quot;tourBusAll&quot;, false)">Tours &amp; Scenic</div>
                <div class="bbp-chip" ng-class="{sel: s.tourBus.all}" ng-click="set(&quot;tourBusAll&quot;, true)">All jobs</div>
              </div>
              <div class="muted small" ng-if="b.installed">{{s.tourBus.all ? 'Used for every job: City Bus, Bus Tour, Scenic and Bus Challenge.' : 'Used for Bus Tour, Regional, Sightseeing and Scenic jobs; City Bus and Bus Challenge use the normal bus.'}} Capacity: {{b.capacity ? b.capacity + ' (bus file)' : 'not known — sit in the bus and set it in Settings › Passenger capacity'}}. Doors: sit in the bus and choose its door control in Settings › Bus controls.</div>
              <div ng-if="!b.installed">
                <div class="muted small">This community bus is not part of BusQuest. {{b.install}}</div>
                <div class="muted small" ng-if="b.modPage">Mod page: <span class="bbp-url">{{b.modPage}}</span></div>
                <div class="muted small" ng-if="b.credits">{{b.credits}}</div>
                <div class="muted small">Installed but not found? Type its folder name (vehicles/<b>name</b>/ inside the mod's zip):</div>
                <div class="bbp-row-in"><input type="text" class="bbp-in" ng-model="ui.tbFolder" placeholder="{{b.override || 'folder name'}}" spellcheck="false">
                  <button class="bbp-mini-btn" ng-click="luaRefresh('setTourBusFolder(' + q(ui.tbFolder || '') + ')')">Use</button></div>
                <div class="muted small">Until it is installed, tours use the normal bus. Nothing else changes.</div>
              </div>
              <button class="bbp-mini-btn" ng-click="luaRefresh('rescanTourBuses()')">Rescan installed vehicles</button>
            </div>
          </div>
        </div>
      </div>

      <!-- Scenic routes wherever you are: made from the real sights and towns around you -->
      <div ng-if="tk()=='scenic' && s.location && s.location.isEarth && !(s.location.tourInside || ui.showRemoteTour)">
        <div class="bbp-sub">🏞️ Scenic routes around {{s.location.label}}</div>
        <div class="muted small">Made from the real sights and towns around you: drive past the sights (no stopping), tourists get off at the end.<span ng-if="s.helper.state!='ready'"> Without the BusQuest helper only BeamNG.Earth's places within 3 km are known: start the helper for sights up to 60 km away.</span></div>
        <button class="bbp-btn" ng-disabled="s.scenicHere.loading || !s.location.lat" ng-click="scenicHereLoad(true)">{{s.scenicHere.loading ? '🔎 Finding scenic routes… ' + (s.scenicHere.elapsed || 0) + ' s' : (s.scenicHere.loaded ? 'Find scenic routes again' : 'Find scenic routes here')}}</button>
        <div class="muted small" ng-if="s.scenicHere.loading && s.scenicHere.elapsed >= 5">The first search in a new place asks OpenStreetMap through the helper and can take up to a minute; after 45 s BusQuest uses what it has.</div>
        <div class="bbp-card bbp-warn" ng-if="s.scenicHere.error">{{s.scenicHere.error}}</div>
        <div class="bbp-mode" ng-repeat="r in s.scenicHere.routes" ng-class="{sel: s.scenicHere.id==r.id}" ng-click="luaRefresh('scenicHereSelect(' + q(r.id) + ')')">
          <span class="bbp-mode-icon">{{r.kind=='One way' ? '🛣️' : (r.name=='Nature & viewpoints' ? '🏔️' : '🏰')}}</span>
          <span class="bbp-mode-txt"><b>{{r.name}}</b><small>{{r.kind}} · {{r.km | number:0}} km · {{r.nSights}} sight{{r.nSights==1 ? '' : 's'}}</small></span>
          <span class="bbp-chev">{{s.scenicHere.id==r.id ? '✓' : ''}}</span>
        </div>
        <div class="bbp-card" ng-repeat="r in s.scenicHere.routes" ng-if="s.scenicHere.id==r.id">
          <div><span class="bbp-badge" style="background:#2e9e6a">S</span><b>{{r.name}}</b></div>
          <div class="row"><span>Start</span><b>{{r.start}}</b></div>
          <div class="row"><span>Destination</span><b>{{r.finish}}</b></div>
          <div class="row"><span>Distance</span><b>≈ {{r.km | number:0}} km (estimated)</b></div>
          <div class="muted small">{{r.sightNames.join(' → ')}}</div>
          <div class="bq-attr">{{s.scenicHere.source=='earth' ? 'Places: BeamNG.Earth (Overture Maps)' : 'Sights © OpenStreetMap contributors (via the BusQuest helper)'}}</div>
        </div>
        <div ng-if="s.scenicHere.id && s.scenicHere.routes.length">
          <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startScenicHere('drive')">🚗 Start here (drive to the first stop)</button>
          <button class="bbp-btn" ng-disabled="!s.earthOk" ng-click="startScenicHere('spawn')">🚌 Spawn bus at first stop</button>
        </div>
        <button class="bbp-mini-btn" ng-if="s.location.tourKm != null" ng-click="ui.showRemoteTour=true">Curated Scenic routes in {{s.location.tourRegion || 'Nordland'}} ({{s.location.tourKm | number:0}} km away)</button>
      </div>

      <!-- Sightseeing: real sights around you, a round trip with drive-through stops -->
      <div ng-if="tk()=='sights'">
        <div class="bbp-card bbp-warn" ng-if="s.location && !s.location.isEarth">Sightseeing tours use real places: load the BeamNG.Earth map.</div>
        <div ng-if="!s.location || s.location.isEarth">
          <div class="muted small">A round trip past real sights around you: viewpoints, castles, monuments, waterfalls, beaches. Tourists board at the start; drive past each sight (no stopping) and bring everyone back.<span ng-if="s.helper.state!='ready'"> Without the BusQuest helper, BeamNG.Earth's own places within 3 km are used.</span></div>
          ${bbpDistanceBlock('tour')}
          <button class="bbp-btn" ng-disabled="s.sights.loading || !s.location.lat" ng-click="luaRefresh('loadSights()')">{{s.sights.loading ? '📸 Finding sights around you…' : (s.sights.preview ? 'Generate another sightseeing tour' : 'Generate sightseeing tour')}}</button>
          <div class="bbp-card bbp-warn" ng-if="s.sights.error">{{s.sights.error}}</div>
          <div class="bbp-card" ng-if="s.sights.preview">
            <div><span class="bbp-badge" style="background:#2e9e6a">S</span><b>{{s.sights.preview.routeName}}</b></div>
            <div class="row"><span>Sights</span><b>{{s.sights.preview.nSights}}</b></div>
            <div class="row"><span>Distance</span><b>≈ {{s.sights.preview.distanceKm | number:0}} km (estimated)</b></div>
            <div class="muted small">{{s.sights.preview.start}} → {{s.sights.preview.sightNames.join(' → ')}} → {{s.sights.preview.start}}</div>
            <div class="bbp-warn small" ng-if="s.sights.stale">You changed the distance: generate again.</div>
            <div class="bq-attr">{{s.sights.source=='earth' ? "Places: BeamNG.Earth (Overture Maps)" : 'Sights © OpenStreetMap contributors (Overpass API, via the BusQuest helper)'}}</div>
          </div>
          <div ng-if="s.sights.preview">
            <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startSights('drive')">🚗 Start here (drive to the first stop)</button>
            <button class="bbp-btn" ng-disabled="!s.earthOk" ng-click="startSights('spawn')">🚌 Spawn bus at first stop</button>
          </div>
        </div>
      </div>

`;
}
function bbpDistanceBlock(mode) {
  var d = "s.distance." + mode;
  return `
      <div class="bbp-sub">Distance</div>
      <div class="bbp-card" ng-if="${d}">
        <div class="bbp-cats">
          <div class="bbp-cat" ng-repeat="c in s.distance.categories" ng-class="{sel: ${d}.category==c.id}"
               ng-click="setCat('${mode}', c.id)"><b>{{c.name}}</b><small>{{c.label}}</small></div>
        </div>
        <div class="bbp-km">
          <input class="bbp-kminput" type="text" inputmode="numeric" maxlength="4"
                 ng-model="km.${mode}" ng-focus="km.edit_${mode}=true" ng-blur="commitKm('${mode}')"
                 ng-keyup="$event.keyCode==13 && $event.target.blur()">
          <span class="bbp-unit">km</span>
          <div class="bbp-arrows">
            <button class="bbp-arrow" ng-click="stepKm('${mode}', 1)" ng-disabled="${d}.km >= ${d}.max">▲</button>
            <button class="bbp-arrow" ng-click="stepKm('${mode}', -1)" ng-disabled="${d}.km <= ${d}.min">▼</button>
          </div>
        </div>
        <div class="muted small center">{{${d}.name}}: {{${d}.min}}–{{${d}.max}} km</div>
        <div class="bbp-warn center" ng-if="km.err_${mode}">{{km.err_${mode}}}</div>
      </div>`;
}

angular.module('beamng.apps')
.directive('busQuestPhone', ['$injector', function ($injector) {
  return {
    template: `
<div class="bbp-wrap">
 <link type="text/css" rel="stylesheet" href="/ui/modules/apps/BusQuestPhone/app.css">

 <!-- ===== BusQuest welcome menu (overlay) ===== -->
 <div class="bq-overlay" ng-if="s.welcome.show">
  <div class="bq-panel">
   <svg class="bq-scene" viewBox="0 0 900 220" preserveAspectRatio="xMidYMax slice" aria-hidden="true">
    <defs><linearGradient id="bqSky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b2a4a"/><stop offset="1" stop-color="#e98f5b"/></linearGradient></defs>
    <rect width="900" height="220" fill="url(#bqSky)"/>
    <circle cx="690" cy="150" r="34" fill="#ffd28a" opacity="0.9"/>
    <path d="M0 170 L110 90 L180 140 L270 60 L360 150 L450 85 L540 150 L640 70 L740 140 L820 100 L900 150 L900 220 L0 220Z" fill="#2c3d5e"/>
    <path d="M0 190 L140 130 L230 175 L330 120 L430 185 L560 125 L680 180 L790 140 L900 180 L900 220 L0 220Z" fill="#1d2a42"/>
    <path d="M-20 220 C 240 175, 520 230, 920 186 L920 220Z" fill="#141c2c"/>
    <path d="M0 214 C 260 185, 540 222, 900 196" stroke="#f5b92e" stroke-width="2" stroke-dasharray="14 12" fill="none" opacity="0.8"/>
   </svg>
   <div class="bq-head">
    <img class="bq-logo" src="/ui/modules/apps/BusQuestPhone/busquest_banner.jpg" alt="BusQuest">
    <div class="bq-headtxt">
    <div class="bq-sub">Tours, Routes &amp; Challenges</div>
    <div class="bq-credit">Created by Shadow · v{{s.welcome.version}}</div>
    </div>
   </div>
   <div class="bq-body">
    <div class="bq-col bq-info">
     <p class="bq-hello">Welcome, driver! Pick where your bus career begins, then take on city lines, long tours and some of the world's most demanding roads.</p>
     <div class="bq-feat"><span>🏙️</span><div><b>City Bus</b><small>Drive passengers around town on real city lines and serve every stop.</small></div></div>
     <div class="bq-feat"><span>🛣️</span><div><b>Bus Tours</b><small>Take passengers on long tours and scenic routes to new destinations.</small></div></div>
     <div class="bq-feat"><span>⛰️</span><div><b>Bus Challenges</b><small>Test your skills on famous mountain passes and narrow, winding roads.</small></div></div>
     <div class="bq-feat"><span>🚪</span><div><b>Passenger System</b><small>Stop at the bus stop, open the doors, let passengers board, close the doors before you leave.</small></div></div>
     <div class="bq-feat"><span>🏆</span><div><b>Career Rewards</b><small>Earn money, get a trip score after every job and unlock achievements.</small></div></div>
     <div class="bq-note">Start in any town in the world. City Bus builds a route from the roads wherever you are; challenge roads are all over the world. Real-world driving needs the BeamNG.Earth map.</div>
    </div>

    <div class="bq-col bq-start">
     <div class="bq-h">Where do you want to start?</div>
     <div class="bq-opts">
      <div class="bq-opt" ng-class="{sel: wq.opt=='search'}" ng-click="wq.opt='search'">🔎 Search a place</div>
      <div class="bq-opt" ng-class="{sel: wq.opt=='current'}" ng-click="wq.opt='current'">📍 Start at my current location</div>
     </div>

     <div ng-if="wq.opt=='search'">
      <div class="bq-search">
       <input type="text" class="bq-input" placeholder="Search country, town or city..." ng-model="wq.text"
              ng-change="wqChange()" ng-keydown="wqKey($event)" autocomplete="off" spellcheck="false">
       <div class="bq-sugg" ng-if="wq.text && (wq.list.length || wq.onlineState=='loading')">
        <div class="bq-item" ng-repeat="r in wq.list" ng-class="{hi: $index==wq.hi}"
             ng-click="wqPick(r)" ng-mouseenter="wq.hi=$index">
         <div class="bq-item-name">{{r.online ? '🌍' : kindIcon(r.kind)}} {{r.name}}</div>
         <div class="bq-item-meta">{{where(r) || r.spot}} · {{r.online ? (r.kindName || 'place') + ' · OpenStreetMap' : r.map}}<span ng-if="r.modes && !r.online"> · {{r.modes}}</span></div>
         <div class="bq-tag" ng-class="{ok: playableHere(r)}">{{catLabel(r)}}</div>
        </div>
        <div class="bq-more" ng-if="wq.onlineState=='loading'">🌍 Searching the world…</div>
        <div class="bq-more" ng-if="wq.total > wq.results.length">{{wq.total - wq.results.length}} more places — type more letters</div>
        <div class="bq-attr">Towns: Natural Earth<span ng-if="wq.online.length"> · Places © OpenStreetMap contributors, search by Photon (komoot) via the BusQuest helper</span></div>
       </div>
       <div class="bq-sugg bq-none" ng-if="wq.text && wq.done && !wq.list.length && wq.onlineState!='loading'">
        "{{wq.text}}" was not found{{wq.onlineState=='off' ? ' in the bundled list of towns with 30 000+ people' : ''}}.<br>
        <small ng-if="wq.onlineState=='off'">Start the <b>BusQuest helper</b> in BeamNG.Earth's Add-ons to search every town and village in the world — or teleport with BeamNG.Earth's own search, then choose <b>📍 Start at my current location</b>.</small>
        <small ng-if="wq.onlineState=='error'">The BusQuest helper could not reach the online search right now. Try again, or teleport with BeamNG.Earth's own search and start at your current location.</small>
        <small ng-if="wq.onlineState=='ok'">No town or city with that name was found. Check the spelling or try a nearby bigger town.</small>
       </div>
      </div>
      <div class="bq-selected" ng-if="s.welcome.selected">
       <small>Selected start</small>
       <b>{{s.welcome.selected.name}}</b>
       <span>{{where(s.welcome.selected)}}{{where(s.welcome.selected) ? ' · ' : ''}}{{s.welcome.selected.map}}</span>
       <span class="muted" ng-if="s.welcome.selected.spot && s.welcome.selected.spot != s.welcome.selected.name && !s.welcome.selected.online">{{s.welcome.selected.spot}}</span>
       <span class="muted" ng-if="s.welcome.selected.snap">{{s.welcome.selected.online ? 'From OpenStreetMap' : 'Town from Natural Earth'}} · you will be placed on the nearest road a bus can use.</span>
       <span class="bq-tag" ng-class="{ok: s.welcome.selected.playable}">{{catLabel(s.welcome.selected)}}</span>
      </div>
      <div class="bq-hint" ng-if="!s.welcome.selected && s.welcome.onEarth">Type any town or city in the world. You start on the nearest road a bus can use.<span ng-if="s.welcome.helper!='ready'"> Towns with 30 000+ people are built in; start the BusQuest helper in BeamNG.Earth's Add-ons to find every town and village.</span></div>
      <div class="bq-hint" ng-if="!s.welcome.selected && !s.welcome.onEarth">You are on {{s.welcome.mapName || 'this map'}}: its own spawn points are <b>✓ playable on this map</b>. Real-world towns are listed too, marked <b>needs BeamNG.Earth</b>.</div>
      <div class="bq-legend"><span class="bq-tag ok">✓ this map</span> spawn point of the map you are on · <span class="bq-tag ok">✓ BeamNG.Earth</span> real place, routes on real roads · <span class="bq-tag">needs BeamNG.Earth</span> load BeamNG.Earth to start there</div>
     </div>

     <div class="bq-selected" ng-if="wq.opt=='current'">
      <small>You start where you are now</small>
      <b>📍 {{s.welcome.current || s.welcome.mapName || 'Current position'}}</b>
      <span>{{s.welcome.mapName}}</span>
     </div>

     <label class="bq-check"><input type="checkbox" ng-model="wq.bus"> Give me a bus at the start <small>(replaces the vehicle you are in)</small></label>
     <div class="bq-error" ng-if="s.welcome.error">{{s.welcome.error}}</div>
     <div class="bq-busy" ng-if="s.welcome.moving">{{movePhase(s.welcome.moving.phase)}} {{s.welcome.moving.name}}…</div>

     <div class="bq-error" ng-if="wq.opt=='search' && s.welcome.selected && s.welcome.selected.playable === false">{{s.welcome.selected.name}} is a real-world place: load the BeamNG.Earth map to start there. On {{s.welcome.mapName}} you can pick one of its spawn points or start at your current location.</div>
     <div class="bq-career" ng-if="s.welcome.hasCareer && s.welcome.career">
      <small>Your career travels with you</small>
      <b>Level {{s.welcome.career.level}} · {{s.welcome.career.rank}}</b>
      <span>Reputation {{s.welcome.career.reputation}} ({{s.welcome.career.tier}}) · {{s.welcome.career.xp | number:0}} XP · {{s.welcome.career.jobs}} jobs</span>
     </div>
     <button class="bq-go" ng-disabled="s.welcome.moving || s.welcome.jobRunning || (wq.opt=='search' && (!s.welcome.selected || s.welcome.selected.playable === false))" ng-click="wqStart()">
      {{s.welcome.hasCareer ? (wq.opt=='current' ? 'Continue here' : 'Travel here — same career') : 'Start Career'}} ›</button>
     <div class="bq-hint" ng-if="s.welcome.jobRunning">A job is running: finish it or use Return to Normal Driving first.</div>
     <button class="bq-later" ng-if="s.welcome.hasCareer" ng-disabled="s.welcome.moving" ng-click="welcomeClose()">Continue Career (stay where I am)</button>
     <button class="bq-later" ng-if="!s.welcome.hasCareer" ng-disabled="s.welcome.moving" ng-click="welcomeClose()">Not now</button>
     <div class="bq-hint" ng-if="s.welcome.hasCareer">Only your location changes: level, XP, reputation, skills, stats, achievements and your saved trip all stay.</div>
    </div>
   </div>
  </div>
 </div>
 <!-- ===== CLOSED: small button, normal driving ===== -->
 <div class="bbp-mini" ng-if="ui.closed" ng-click="openPhone()" title="Open BusQuest Phone">
  <span class="bbp-mini-icon">🚌</span>
  <span class="bbp-mini-txt" ng-if="s.job && !s.job.boarding">{{s.job.ref}} · {{s.job.next}}</span>
  <span class="bbp-mini-txt bbp-mini-wait" ng-if="s.job.boarding && !s.job.boarding.ticketed">⏱ Drive in {{s.job.boarding.driveIn}} s</span>
  <span class="bbp-mini-txt bbp-mini-wait" ng-if="s.job.boarding && s.job.boarding.ticketed">🎫 Tickets</span>
 </div>

 <div class="bbp-phone" ng-if="!ui.closed">
  <div class="bbp-notch"></div>
  <div class="bbp-status">
    <span>{{s.clock || '--:--'}}</span>
    <span class="bbp-earth" ng-class="{ok: s.earthOk}">● {{s.earthOk ? 'Earth' : 'offline'}}</span>
    <span class="bbp-close" ng-click="closePhone()" title="Close phone">✕</span>
  </div>

  <!-- ===== SUMMARY ===== -->
  <div class="bbp-screen" ng-if="s.summary && !s.job">
    <div class="bbp-title" ng-if="s.summary.mode=='challenge'">{{s.summary.aborted ? 'Challenge ended' : 'Challenge complete'}}</div>
    <div class="bbp-title" ng-if="s.summary.mode!='challenge'">{{s.summary.aborted ? (s.summary.mode=='tour' || s.summary.mode=='scenic' ? 'Tour ended' : 'Route ended') : (s.summary.mode=='scenic' ? 'Scenic tour complete' : (s.summary.mode=='tour' ? 'Tour complete' : 'Route complete'))}}</div>
    <!-- trip report -->
    <div class="bbp-card bbp-report" ng-if="!s.summary.aborted && s.summary.report">
      <div class="bbp-sub">Trip report</div>
      <div class="bbp-grade" ng-class="gradeClass(s.summary.report.label)">{{s.summary.report.label}} <small>{{s.summary.report.score}} / 100</small></div>
      <div class="row"><span>Job completed</span><b>✓ {{s.summary.routeName}}</b></div>
      <div class="row"><span>Route completion</span><b>{{s.summary.report.completion}} % ({{s.summary.served}} {{s.summary.mode=='challenge' || s.summary.mode=='scenic' ? 'points' : 'stops'}})</b></div>
      <div class="row"><span>Passengers delivered</span><b>{{s.summary.report.delivered}}</b></div>
      <div class="row" ng-if="s.summary.report.damageKnown"><span>Damage</span><b>{{s.summary.report.crash ? 'Crash / major damage' : (s.summary.report.damage > 0 ? 'Some (' + s.summary.report.damage + ')' : 'None')}}</b></div>
      <div class="row" ng-repeat="p in s.summary.report.penalties"><span class="muted">− {{p.what}}</span><b class="bad">−{{p.pts}}</b></div>
      <div class="row" ng-if="s.summary.report.fuel"><span>Fuel used</span><b>{{s.summary.report.fuel.usedL}} L · {{s.summary.report.fuel.l100}} L/100 km</b></div>
      <div class="muted small" ng-if="!s.summary.report.fuel && s.summary.report.fuelReason">Fuel bonus not used: {{s.summary.report.fuelReason}}.</div>
      <div class="row"><span>Money earned</span><b>{{s.summary.report.basePay | number:0}} kr</b></div>
      <div class="row" ng-if="s.summary.report.ratingBonus > 0"><span>Rating bonus ({{s.summary.report.label}})</span><b class="good">+{{s.summary.report.ratingBonus | number:0}} kr</b></div>
      <div class="row" ng-if="s.summary.report.fuelBonus > 0"><span>Fuel bonus</span><b class="good">+{{s.summary.report.fuelBonus | number:0}} kr</b></div>
      <div class="row"><span><b>Total</b></span><b class="good">{{s.summary.report.total | number:0}} kr</b></div>
      <div class="row" ng-repeat="a in s.summary.report.achievements"><span>🏆 {{a.name}}</span><b class="good">+{{a.reward}} kr</b></div>
    </div>
    <!-- Driver report: level, XP, reputation, passengers, skills (career.lua + driverSkill.lua) -->
    <div class="bbp-card bbp-skill" ng-if="!s.summary.aborted && s.summary.skill">
      <div class="bbp-sub">Driver Report</div>
      <div class="bbp-skill-top">
        <div class="bbp-skill-ring" ng-class="skillClass(s.summary.skill.overall)"><b>{{s.summary.skill.overall}}</b><small>{{s.summary.skill.label}}</small></div>
        <div class="bbp-skill-rank" ng-if="s.summary.skill.career">
          <div><span class="bbp-lv">Lv {{s.summary.skill.career.after.level}}</span> <span class="bbp-rank-badge" ng-class="'lv' + rankTier(s.summary.skill.career.after.level)">{{s.summary.skill.career.after.rank}}</span></div>
          <div class="good small" ng-if="s.summary.skill.career.levelUp">⭐ Level up!<span ng-if="s.summary.skill.career.rankUp"> New rank!</span></div>
          <div class="muted small" ng-if="s.summary.skill.vip">⭐ VIP charter</div>
        </div>
      </div>
      <div ng-if="s.summary.skill.career">
        <div class="row"><span>XP earned</span><b class="good">+{{s.summary.skill.career.xp | number:0}} XP</b></div>
        <div class="row small muted" ng-repeat="l in s.summary.skill.career.xpLines"><span>· {{l.what}}</span><span>{{l.xp > 0 ? '+' : ''}}{{l.xp}}</span></div>
        <div class="bbp-bar"><div class="lvbar" ng-style="{width: xpPct(s.summary.skill.career) + '%'}"></div></div>
        <div class="muted small" ng-if="s.summary.skill.career.nextLevelXp">{{(s.summary.skill.career.nextLevelXp - s.summary.skill.career.after.xp) | number:0}} XP to level {{s.summary.skill.career.after.level + 1}}</div>
        <div class="row"><span>Reputation</span><b>{{s.summary.skill.career.before.reputation | number:0}} → {{s.summary.skill.career.after.reputation | number:0}}
          <span ng-class="{good: s.summary.skill.career.repChange > 0, bad: s.summary.skill.career.repChange < 0}">({{s.summary.skill.career.repChange > 0 ? '+' : ''}}{{s.summary.skill.career.repChange}})</span></b></div>
        <div class="row small muted" ng-repeat="l in s.summary.skill.career.repLines"><span>· {{l.what}}</span><span ng-class="{bad: l.rep < 0, good: l.rep > 0}">{{l.rep > 0 ? '+' : ''}}{{l.rep}}</span></div>
        <div class="muted small">Standing: <b>{{s.summary.skill.career.after.tier}}</b></div>
      </div>
      <div class="row"><span>Passenger satisfaction</span><b>{{s.summary.skill.satisfaction != null ? s.summary.skill.satisfaction + ' / 100 · ' + satLabel(s.summary.skill.satisfaction) : 'not rated'}}</b></div>
      <div class="bbp-skill-cat" ng-repeat="c in skillCats">
        <span>{{c.name}}</span>
        <div class="bbp-bar"><div ng-class="skillClass(s.summary.skill.scores[c.id])" ng-style="{width: (s.summary.skill.scores[c.id] || 0) + '%'}"></div></div>
        <b>{{s.summary.skill.scores[c.id] != null ? s.summary.skill.scores[c.id] : '—'}}</b>
      </div>
      <div class="bbp-fb good" ng-repeat="m in s.summary.skill.career.messages">★ {{m}}</div>
      <div class="bbp-fb good" ng-repeat="u in s.summary.skill.career.unlocked">🔓 Unlocked: {{u}}</div>
      <div class="bbp-fb good" ng-repeat="g in s.summary.skill.good">✓ {{g}}</div>
      <div class="bbp-fb bad" ng-repeat="b in s.summary.skill.bad">✗ {{b}}</div>
      <div class="muted small" ng-repeat="n in s.summary.skill.notes">ⓘ {{n}}</div>
      <div class="muted small">Driver Rating (skills average): {{s.summary.skill.profileAfter | number:1}}<span ng-if="!s.summary.skill.first"> ({{s.summary.skill.delta > 0 ? '+' : ''}}{{s.summary.skill.delta | number:1}})</span></div>
    </div>
    <div class="bbp-card" ng-if="s.summary.aborted && s.summary.abandon && s.summary.abandon.repCrash < 0">
      <div class="bbp-warn">No XP for a job that was ended early, and its collisions still count:</div>
      <div class="row small" ng-repeat="c in s.summary.abandon.crashes"><span>· Collision: {{c.name}}</span><b class="bad">{{c.rep}}</b></div>
      <div class="muted small">Reputation now {{s.summary.abandon.reputation}}.</div>
    </div>
    <div class="bbp-card center" ng-if="s.summary.mode=='challenge'">
      <div class="muted">{{s.summary.routeName}}<span ng-if="s.summary.country"> · {{s.summary.country}}</span></div>
      <div class="muted small" ng-if="s.summary.difficulty">Difficulty {{s.summary.difficulty}}/10 · {{s.summary.difficultyLabel}}</div>
      <div class="muted small" ng-if="s.summary.startName">{{s.summary.startName}} → {{s.summary.destination}}</div>
      <div class="bbp-stars" ng-if="!s.summary.aborted">{{stars(s.summary.rating)}} <small>{{s.summary.rating}} · smooth driving</small></div>
      <div class="bbp-money">{{s.summary.distanceKm | number:1}} km</div>
      <div class="muted small">distance driven</div>
    </div>
    <div class="bbp-card center" ng-if="s.summary.mode=='tour' && !s.summary.aborted">
      <div class="muted">Welcome to</div>
      <div class="bbp-big">{{s.summary.destination}}</div>
      <div class="muted small">{{s.summary.routeName}}</div>
    </div>
    <div class="bbp-card center" ng-if="s.summary.mode!='challenge'">
      <span class="bbp-badge big" ng-style="{background: s.summary.color || '#555'}">{{s.summary.ref}}</span>
      <div class="bbp-dest">→ {{s.summary.destination}}</div>
      <div class="bbp-stars" ng-if="!s.summary.aborted">{{stars(s.summary.rating)}} <small>{{s.summary.rating}}</small></div>
      <div class="bbp-money">{{s.summary.earnings | number:0}} kr</div>
    </div>
    <div class="bbp-card" ng-if="!s.summary.aborted">
      <div class="row"><span>{{s.summary.mode=='challenge' ? 'Checkpoints' : 'Stops served'}}</span><b>{{s.summary.served}}</b></div>
      <div class="row"><span>Passengers boarded</span><b>{{s.summary.passengers}}</b></div>
      <div class="row" ng-if="s.summary.tickets"><span>Tickets issued · rejected</span><b>{{s.summary.tickets.issued}} · {{s.summary.tickets.rejected}}</b></div>
      <div class="row" ng-if="s.summary.left !== undefined"><span>Passengers who left</span><b>{{s.summary.left}}</b></div>
      <div class="row" ng-if="s.summary.capacity"><span>Bus capacity</span><b>{{s.summary.capacity}}</b></div>
      <div class="row"><span>Harsh driving</span><b>{{s.summary.harsh}}</b></div>
      <div class="row" ng-if="s.summary.mode!='challenge'"><span>Drove off with doors open</span><b>{{s.summary.doorWarnings || 0}}</b></div>
      <div class="row"><span>Distance driven</span><b>{{s.summary.distanceKm | number:1}} km</b></div>
      <div class="row"><span>Route (planned)</span><b>{{s.summary.plannedKm | number:1}} km</b></div>
      <div class="row"><span>Driving time</span><b>{{s.summary.time}}</b></div>
    </div>
    <button class="bbp-btn primary" ng-if="s.summary.mode=='scenic'" ng-click="newScenic()">Another scenic tour</button>
    <button class="bbp-btn primary" ng-if="s.summary.mode=='tour'" ng-click="newTour()">
      {{s.summary.aborted ? 'Plan another tour' : 'New tour from ' + s.summary.destination}}</button>
    <button class="bbp-btn primary" ng-if="s.summary.mode=='challenge'" ng-click="newChallenge()">Generate another challenge</button>
    <button class="bbp-btn" ng-if="s.summary.mode=='challenge'" ng-click="continuePlaying()">Continue playing</button>
    <button class="bbp-btn primary" ng-if="s.summary.mode=='city' || !s.summary.mode" ng-click="newRoute()">New route</button>
    <button class="bbp-btn" ng-click="normalDriving()">Return to Normal Driving</button>
  </div>

  <!-- ===== ACTIVE JOB ===== -->
  <div class="bbp-screen" ng-if="s.job">
    <div class="bbp-jobhead" ng-style="{background: s.job.color}">
      <span class="bbp-badge white">{{s.job.ref}}</span>
      <span class="bbp-headdest">{{s.job.headsign}}</span>
    </div>

    <div class="bbp-card" ng-if="s.job.phase=='teleporting' || s.job.phase=='spawning' || s.job.phase=='orienting'">
      <div class="bbp-big">Getting your bus ready…</div>
      <div class="muted">Loading {{s.job.spawnName || s.job.stops[0].name}} in BeamNG.Earth</div>
    </div>
    <div class="bbp-card" ng-if="s.job.phase=='swapping'">
      <div class="bbp-big">Swapping to the bus…</div>
      <div class="muted">Your vehicle is stored and comes back with Return to Normal Driving.</div>
    </div>

    <div class="bbp-card next" ng-if="s.job.phase=='driving'">
      <div class="muted" ng-if="!s.job.notInService && s.job.mode!='challenge' && s.job.mode!='scenic'">Next stop · {{s.job.served+1}} of {{s.job.total}}</div>
      <div class="muted" ng-if="!s.job.notInService && s.job.mode=='scenic'">{{s.job.nextPass ? 'Sight · drive past' : 'Stop here'}} · {{s.job.served+1}} of {{s.job.total}}</div>
      <div class="muted" ng-if="s.job.mode=='challenge'">{{s.job.nextPass ? 'Checkpoint · drive through' : 'Finish · stop here'}} · {{s.job.served+1}} of {{s.job.total}}</div>
      <div class="bbp-nis" ng-if="s.job.notInService">Not in service · drive to the first stop</div>
      <div class="muted small" ng-if="s.job.ownVehicle && !s.job.nextPass">Your own vehicle: enter the stop marker slowly and you get the bus there.</div>
      <div class="bbp-big">{{s.job.next}}</div>
      <div class="bbp-dist">{{fmtDist(s.job.dist)}}</div>
      <div class="bbp-hint" ng-if="s.job.dist <= s.job.stopRadius && !s.job.nextPass && !s.job.proc">Stop the bus here</div>
      <div class="bbp-warn" ng-if="!s.job.inBus">Get back in your bus!</div>
      <button class="bbp-mini-btn" ng-if="s.job.canSkip" ng-click="luaRefresh('skipStop()')">Skip this sight (no road to it)</button>
    </div>

    <!-- bus stop procedure: stop → open doors (passengers) → close doors -->
    <div class="bbp-card bbp-proc" ng-if="s.job.procOn && s.job.phase=='driving' && (!s.job.nextPass || s.job.doorsOpen)">
      <div class="bbp-steps">
        <span ng-class="stepClass(0)">1 Stop</span><span ng-class="stepClass(1)">2 Open doors · passengers</span><span ng-class="stepClass(2)">3 Close doors</span>
      </div>
      <div class="bbp-doorstate" ng-class="{open: s.job.doorsOpen}">Doors: <b>{{s.job.doorsOpen ? 'OPEN' : 'closed'}}</b></div>
      <div class="muted small" ng-if="!s.job.proc">Stop inside the marker, then open the doors.</div>
      <div class="muted small" ng-if="s.job.proc.step=='boarded'">{{s.job.proc.off}} off · {{s.job.proc.on}} on · boarding complete, close the doors.</div>
      <!-- timed boarding: countdown until you can drive -->
      <div class="bbp-board" ng-if="s.job.boarding">
        <div class="bbp-board-count" ng-if="!s.job.boarding.ticketed"><small>You can drive in</small><b>{{s.job.boarding.driveIn}} s</b></div>
        <div class="bbp-board-count" ng-if="s.job.boarding.ticketed"><small>Tickets</small><b>{{s.job.boarding.ticket ? 'Waiting' : '…'}}</b></div>
        <div class="bbp-warn small" ng-if="s.job.boarding.ticket">{{s.job.boarding.ticket.icon}} #{{s.job.boarding.ticket.num}} wants a ticket to <b>{{s.job.boarding.ticket.dest}}</b>: use the <b>Ticket Machine</b> app (UI Apps › BusQuest Ticket Machine).</div>
        <div class="muted small center">{{s.job.boarding.left}} passenger{{s.job.boarding.left==1 ? '' : 's'}} still getting on or off</div>
        <div class="bbp-door" ng-if="s.job.boarding.front">
          <div><small>Front door · getting on</small> <span>{{s.job.boarding.front.icon}} {{s.job.boarding.front.name}}</span> <b>{{s.job.boarding.front.left}} s</b></div>
          <div class="bbp-bar"><div ng-style="{width: s.job.boarding.front.pct + '%'}"></div></div>
        </div>
        <div class="bbp-door" ng-if="s.job.boarding.rear">
          <div><small>Rear door · getting off</small> <span>{{s.job.boarding.rear.icon}} {{s.job.boarding.rear.name}}</span> <b>{{s.job.boarding.rear.left}} s</b></div>
          <div class="bbp-bar off"><div ng-style="{width: s.job.boarding.rear.pct + '%'}"></div></div>
        </div>
        <div class="bbp-warn" ng-if="s.job.boarding.full">The bus is full: the next passenger waits until someone gets off.</div>
        <div class="bbp-queue" ng-if="s.job.boarding.queue.length">
          <small>Waiting to get on ({{s.job.boarding.waitingOn - 1}}):</small>
          <span ng-repeat="q in s.job.boarding.queue" title="{{q.name}}">{{q.icon}} {{q.s}}s</span>
        </div>
      </div>
      <div class="bbp-procbtns">
        <button class="bbp-pbtn" ng-disabled="s.job.doorsOpen" ng-click="busStep('open')">🚪 Open doors</button>
        <button class="bbp-pbtn" ng-disabled="!s.job.doorsOpen || s.job.boarding" ng-click="busStep('close')">{{s.job.boarding ? (s.job.boarding.ticketed ? '🎫 Tickets…' : '⏱ ' + s.job.boarding.driveIn + ' s') : '🚪 Close doors'}}</button>
      </div>
      <div class="bbp-warn" ng-if="s.job.doorsOpen">Close the passenger doors before departing.</div>
      <div class="muted small bbp-fix">Used the bus's own key?
        <a ng-if="!s.job.doorsOpen" ng-click="lua('busQuest.doorsAre(true); busQuest.requestState()')">My doors are open</a>
        <a ng-if="s.job.doorsOpen" ng-click="lua('busQuest.doorsAre(false); busQuest.requestState()')">My doors are closed</a></div>
      <div class="muted small" ng-if="s.controls.steps && anySimulated()">Doors are simulated on this bus. See Settings › Bus controls.</div>
    </div>

    <!-- passenger counter -->
    <div class="bbp-card bbp-pax" ng-if="s.job.phase=='driving' || s.job.onboard > 0">
      <div class="bbp-pax-top"><span>Passengers:</span> <b>{{s.job.onboardShown}} / {{s.job.capacity}}</b></div>
      <div class="bbp-bar"><div ng-style="{width: (100 * s.job.onboardShown / s.job.capacity) + '%'}"></div></div>
      <div class="bbp-seats" ng-if="s.job.seats.length" title="Passengers on board"><span ng-repeat="p in s.job.seats track by $index">{{p}}</span></div>
      <div class="bbp-pax-row">
        <span>{{s.job.seatsFree}} seats free</span>
        <span>Boarded {{s.job.boardedTotal}} · Left {{s.job.leftTotal}}</span>
      </div>
      <div class="muted small" ng-if="s.job.lastExchange">{{s.job.lastExchange.stop}}: {{s.job.lastExchange.off}} off · {{s.job.lastExchange.on}} on</div>
      <div class="muted small" ng-if="s.job.seatsOn && s.job.seated">🪑 {{s.job.seated.shown}} sitting in the bus ({{s.job.seated.seats}} seats)<span ng-if="s.job.onboardShown > s.job.seated.shown"> · {{s.job.onboardShown - s.job.seated.shown}} standing (not shown)</span></div>
      <div class="muted small" ng-if="s.job.seatsOn && !s.job.seated && s.job.onboardShown > 0">🪑 This bus has no seats the game can fill (needs BeamNG 0.40's seat system; most mod buses don't have it).</div>
    </div>

    <div class="bbp-tiles">
      <div><small>Km left</small><b>{{s.job.kmLeft | number:1}}</b></div>
      <div ng-if="s.job.mode!='challenge'"><small>Earned</small><b>{{s.job.earnings | number:0}}</b></div>
      <div ng-if="s.job.mode=='challenge'"><small>Harsh</small><b>{{s.job.harsh}}</b></div>
      <div ng-if="s.job.mode=='challenge'"><small>Done</small><b>{{s.job.served}}/{{s.job.total}}</b></div>
    </div>

    <div class="bbp-stops">
      <div class="bbp-more" ng-if="s.job.mode!='challenge' && s.job.idx > 1" style="opacity:1"><b>Next: stop {{s.job.idx - 1}} of {{s.job.total}}</b></div>
      <div class="bbp-more" ng-if="s.job.moreBefore">⋮</div>
      <div class="bbp-stop" ng-repeat="st in s.job.stops" ng-class="{done: st.done, cur: st.current}">
        <span class="dot" ng-style="{borderColor: s.job.color, background: st.done ? s.job.color : ''}"></span>
        <span class="name"><small class="muted" ng-if="st.n > 0">{{st.n}}.</small> {{st.name}}</span>
        <span class="tag" ng-if="st.first">start</span>
        <span class="tag" ng-if="st.last">end</span>
      </div>
      <div class="bbp-more" ng-if="s.job.moreAfter">⋮ {{s.job.total - s.job.served}} stops left</div>
    </div>
    <button class="bbp-btn primary" ng-click="returnToNormal()">Return to Normal Driving</button>
    <div class="muted small">Saves your trip and stops the bus job; resume it later from the Bus Jobs menu.</div>
    <button class="bbp-btn danger" ng-click="lua('busQuest.endJob()')">{{s.job.mode=='tour' ? 'End tour' : (s.job.mode=='challenge' ? 'End challenge' : 'End route')}}</button>
  </div>

  <!-- ===== HOME / LINES / STATS / SETTINGS ===== -->
  <div class="bbp-screen" ng-if="!s.job && !s.summary">
    <!-- main menu -->
    <div ng-if="ui.tab=='home' && ui.screen=='menu'">
      <img class="bbp-logo" src="/ui/modules/apps/BusQuestPhone/busquest_banner.jpg" alt="BusQuest">
      <div class="bbp-title">Bus Jobs</div>
      <div class="bbp-rank-line" ng-if="s.career" ng-click="go('profile')"><span class="bbp-lv">Lv {{s.career.level}}</span> <span class="bbp-rank-badge" ng-class="'lv' + rankTier(s.career.level)">{{s.career.rank}}</span> <small>Reputation {{s.career.reputation}}</small></div>
      <div class="bbp-loc">📍 {{s.location ? s.location.label : 'Locating…'}}<small ng-if="s.location && s.location.onEarth"> · BeamNG.Earth</small></div>
      <div class="bbp-card" ng-if="!s.earthOk"><div class="bbp-warn">{{s.earthMsg}}</div></div>
      <!-- saved trip -->
      <div class="bbp-card bbp-saved" ng-if="s.savedTrip">
        <div class="bbp-sub">Saved trip · {{s.savedTrip.savedAt}}</div>
        <div><span class="bbp-badge" ng-style="{background: s.savedTrip.color}">{{s.savedTrip.ref}}</span>
          <b>{{modeName(s.savedTrip.mode)}}</b> · {{s.savedTrip.routeName}}</div>
        <div class="row" ng-if="s.savedTrip.city"><span>City</span><b>{{s.savedTrip.city}}</b></div>
        <div class="row"><span>From → to</span><b>{{s.savedTrip.start}} → {{s.savedTrip.destination}}</b></div>
        <div class="row"><span>Current stop</span><b>{{s.savedTrip.currentStop}}</b></div>
        <div class="row"><span>Progress</span><b>{{s.savedTrip.served}} of {{s.savedTrip.total}} stops · {{s.savedTrip.km | number:1}} km</b></div>
        <div class="row"><span>Passengers</span><b>{{s.savedTrip.onboard}} / {{s.savedTrip.capacity}}</b></div>
        <div class="row" ng-if="s.savedTrip.selectedDistance"><span>Distance</span><b>{{s.savedTrip.selectedDistance.name}} · {{s.savedTrip.selectedDistance.km}} km</b></div>
        <div class="muted small" ng-if="s.savedTrip.procStep=='boarded'">Saved after boarding at this stop: it counts as done, you continue to the next stop.</div>
        <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="resume('spawn')">🚌 Resume: spawn bus at last stop</button>
        <button class="bbp-btn" ng-disabled="!s.earthOk" ng-click="resume('drive')">🚗 Resume: drive there yourself</button>
        <button class="bbp-btn danger" ng-click="deleteSaved()">{{ui.confirmDelete ? 'Tap again to delete the saved trip' : 'Delete saved trip'}}</button>
        <div class="muted small">Starting a new route, tour or challenge replaces this saved trip.</div>
      </div>
      <div class="bbp-mode" ng-click="go('city')">
        <span class="bbp-mode-icon">🏙️</span>
        <span class="bbp-mode-txt"><b>City Bus</b><small>Local lines and stops</small></span>
        <span class="bbp-chev">›</span>
      </div>
      <div class="bbp-mode" ng-click="go('tour')">
        <span class="bbp-mode-icon">🛣️</span>
        <span class="bbp-mode-txt"><b>Bus Tour</b><small>Long trips between cities</small></span>
        <span class="bbp-chev">›</span>
      </div>
      <div class="bbp-mode" ng-click="go('challenge')">
        <span class="bbp-mode-icon">⛰️</span>
        <span class="bbp-mode-txt"><b>Bus Challenge</b><small>Narrow, steep and winding roads</small></span>
        <span class="bbp-chev">›</span>
      </div>
      <div class="bbp-mode" ng-click="go('profile')">
        <span class="bbp-mode-icon">👤</span>
        <span class="bbp-mode-txt"><b>Driver Profile</b><small>Level {{s.career.level}} {{s.career.rank}} · {{s.career.tier}}</small></span>
        <span class="bbp-chev">›</span>
      </div>
      <button class="bbp-btn" ng-click="welcomeOpen()">🧭 Travel to another place · same career</button>
      <button class="bbp-btn" ng-click="returnToNormal()">Return to Normal Driving</button>
      <div class="muted small" ng-if="s.storedCar">Your {{s.storedCar.model}} is stored at {{s.storedCar.stop}}: Return to Normal Driving brings it back.</div>
    </div>

    <!-- City Bus: 1 area · 2 line · 3+4 distance · 5 start -->
    <!-- Driver Profile: bus-company style driver card -->
    <div ng-if="ui.tab=='home' && ui.screen=='profile'">
      <div class="bbp-head"><span class="bbp-back" ng-click="go('menu')">‹</span>Driver Profile</div>
      <div class="bbp-card bbp-idcard" ng-if="s.career">
        <div class="bbp-id-top">
          <div class="bbp-skill-ring big lvring"><b>{{s.career.level}}</b><small>level</small></div>
          <div>
            <div class="muted small">BusQuest driver</div>
            <div class="bbp-rank-badge big" ng-class="'lv' + rankTier(s.career.level)">{{s.career.rank}}</div>
            <div class="muted small">{{s.career.xp | number:0}} XP</div>
          </div>
        </div>
        <div class="bbp-bar"><div class="lvbar" ng-style="{width: s.career.progress + '%'}"></div></div>
        <div class="muted small" ng-if="s.career.xpNeed != null">{{s.career.xpInto | number:0}} / {{(s.career.nextXp - s.career.levelXp) | number:0}} XP · {{s.career.xpNeed | number:0}} XP to level {{s.career.level + 1}}<span ng-if="s.career.nextRank"> · {{s.career.nextRank}} at level {{s.career.nextRankLevel}}</span></div>
        <div class="muted small" ng-if="s.career.xpNeed == null">Top level reached.</div>
      </div>
      <div class="bbp-card" ng-if="s.career">
        <div class="row"><span>Reputation</span><b>{{s.career.reputation}} / 1000</b></div>
        <div class="bbp-bar"><div ng-class="repClass(s.career.reputation)" ng-style="{width: s.career.repProgress + '%'}"></div></div>
        <div class="muted small"><b>{{s.career.tier}}</b> · goes up with safe, comfortable jobs, down with crashes and poor service. It always recovers with good driving.<span ng-if="s.career.safeStreak > 0"> Safe jobs in a row: {{s.career.safeStreak}}.</span></div>
      </div>
      <div class="bbp-sub">Career</div>
      <div class="bbp-card" ng-if="s.career">
        <div class="row"><span>Jobs completed</span><b>{{s.career.jobs}}</b></div>
        <div class="row"><span>Distance driven</span><b>{{s.career.distanceKm | number:1}} km</b></div>
        <div class="row"><span>Passengers transported</span><b>{{s.career.passengers | number:0}}</b></div>
        <div class="row"><span>Best job rating</span><b>{{s.career.bestJob || '—'}}</b></div>
        <div class="row"><span>Passenger satisfaction</span><b>{{s.career.satisfactionAvg != null ? s.career.satisfactionAvg + ' / 100' : '—'}}</b></div>
        <div class="row" ng-if="s.career.satisfaction.length"><span>Last jobs</span><b class="bbp-recent"><span ng-repeat="r in s.career.satisfaction track by $index" ng-class="skillClass(r)">{{r}}</span></b></div>
      </div>
      <div class="bbp-sub">Skills</div>
      <div class="bbp-card" ng-if="s.profile">
        <div class="bbp-skill-cat" ng-repeat="c in s.profile.cats">
          <span>{{c.name}}</span>
          <div class="bbp-bar"><div ng-class="skillClass(c.score)" ng-style="{width: (c.score || 0) + '%'}"></div></div>
          <b>{{c.score != null ? c.score : '—'}}</b>
        </div>
        <div class="muted small">Your average over recent jobs (recorded while driving). Driver Rating: {{s.profile.rated ? s.profile.rating : '—'}}.</div>
      </div>
      <div class="bbp-sub">Career unlocks</div>
      <div class="bbp-card" ng-if="s.career">
        <div class="bbp-perk" ng-repeat="u in s.career.unlocks" ng-class="{on: u.open}">
          <span>{{u.open ? '✓' : '🔒'}}</span>
          <span><b>{{u.name}}</b><small>{{u.desc}} · {{u.open ? 'open' : 'level ' + u.level + (u.reputation ? ' and ' + u.reputation + '+ reputation' : '')}}</small></span>
        </div>
        <div class="muted small">Normal City Bus jobs, tours and challenges are always open. No money is needed for anything here.</div>
      </div>
    </div>

    <div ng-if="ui.tab=='home' && ui.screen=='city'">
      <div class="bbp-head"><span class="bbp-back" ng-click="go('menu')">‹</span>City Bus <small>{{(!s.location || s.location.cityInside || ui.showRemoteCity) ? s.city : s.location.label}}</small></div>
      <div class="bbp-card bbp-away" ng-if="s.location && !s.location.cityInside">
        <div><b>No City Bus lines here</b> <small class="muted">📍 {{s.location.label}}</small></div>
        <div class="muted small" ng-if="s.location.onEarth && s.cityBus.nearby.state=='loading'">🔎 Loading the real bus lines around you from OpenStreetMap<span ng-if="s.cityBus.nearby.norway"> (Entur if it has none)</span>… {{s.cityBus.nearby.elapsed || 0}} s<br><span ng-if="s.cityBus.nearby.elapsed >= 10">A big city can take a minute or two the first time; after that it is saved and loads at once.</span></div>
        <div class="muted small" ng-if="s.location.onEarth && s.cityBus.nearby.state=='none' && s.helper.version != '1.0.0'">
          <span ng-if="s.cityBus.nearby.routes == null">OpenStreetMap has no bus lines with named stops mapped around here.</span>
          <span ng-if="s.cityBus.nearby.routes === 0">OpenStreetMap has no bus routes mapped in this area (only single bus stops may be mapped).</span>
          <span ng-if="s.cityBus.nearby.routes > 0">OpenStreetMap has {{s.cityBus.nearby.routes}} bus route{{s.cityBus.nearby.routes==1 ? '' : 's'}} here, but none with 3 or more named stops.</span>
          The local route below uses the real bus stops around you instead.</div>
        <div class="bbp-warn small" ng-if="s.location.onEarth && s.helper.state=='ready' && s.helper.version == '1.0.0'">Your BusQuest helper is out of date (1.0.0): it misses the bus lines of many cities (e.g. in Norway). Replace busquest_helper.py with the one from this download and restart it in BeamNG.Earth's Add-ons.</div>
        <div class="bbp-warn small" ng-if="s.location.onEarth && s.helper.state=='ready' && (s.helper.version=='1.0.1' || s.helper.version=='1.0.2' || s.helper.version=='1.0.3' || s.helper.version=='1.0.4')">Update your BusQuest helper ({{s.helper.version}} → 1.0.5): the stops sit where the bus-stop sign and shelter are (not up to 30 m away on the road), and it reads bus routes mapped the older way (for example Oshawa / Durham Region). Replace busquest_helper.py with the one from this download and restart it in BeamNG.Earth's Add-ons.</div>
        <div class="bbp-warn small" ng-if="s.location.onEarth && s.cityBus.nearby.state=='none' && s.cityBus.nearby.norway && (s.helper.version=='1.0.1' || s.helper.version=='1.0.2')">Your BusQuest helper ({{s.helper.version}}) can't use Entur yet. Replace busquest_helper.py with 1.0.3 from this download and restart it: it loads Norway's real bus lines from Entur where OpenStreetMap has none (for example Stavanger).</div>
        <button class="bbp-mini-btn" ng-if="s.location.onEarth && s.cityBus.nearby.state=='none'" ng-click="luaRefresh('loadNearbyLines(true)')">Look again</button>
        <div class="muted small" ng-if="s.location.onEarth && s.cityBus.nearby.state=='failed'">Real bus lines could not be loaded ({{s.cityBus.nearby.error}}).</div>
        <button class="bbp-mini-btn" ng-if="s.location.onEarth && s.cityBus.nearby.state=='failed'" ng-click="luaRefresh('loadNearbyLines(true)')">Try again</button>
        <div class="muted small" ng-if="!s.location.onEarth">BusQuest's built-in lines need the BeamNG.Earth map.</div>
        <div class="muted small" ng-if="s.location.onEarth && s.cityBus.nearby.state!='loading'" ng-repeat="c in s.location.cities">BusQuest's built-in lines: {{c.name}}{{c.country ? ', ' + c.country : ''}} · {{c.km | number:0}} km away.</div>
        <div class="muted small" ng-if="s.location.onEarth && s.cityBus.nearby.state=='nohelper'">Start the <b>BusQuest helper</b> in BeamNG.Earth's Add-ons to drive the real bus lines of any city.</div>
        <button class="bbp-mini-btn" ng-if="s.location.onEarth && !ui.showRemoteCity && s.cityBus.nearby.state!='loading' && s.location.cities.length" ng-click="ui.showRemoteCity=true; luaRefresh('showRemoteCities()')">Show them anyway (Spawn bus teleports you there)</button>
      </div>

      <!-- local route: generated from the real roads around you -->
      <div ng-if="s.location && !s.location.cityInside && !ui.showRemoteCity">
        <div class="bbp-sub">🛣️ Local route here</div>
        <div class="muted small">A City Bus route on {{s.location.onEarth ? 'the real roads around you' : 'this map’s roads'}}.<span ng-if="s.location.onEarth && s.helper.state=='ready'"> It stops at the real bus stops along the way when OpenStreetMap has them; otherwise the stops are generated.</span><span ng-if="!(s.location.onEarth && s.helper.state=='ready')"> The stops are generated, not real bus stops.</span></div>
        ${bbpDistanceBlock('city')}
        <button class="bbp-btn" ng-disabled="s.cityBus.local.loading" ng-click="luaRefresh('generateLocal()')">{{s.cityBus.local.loading ? '🔎 Finding the bus stops around you…' : (s.cityBus.local.preview ? 'Generate another local route' : 'Generate local route')}}</button>
        <div class="bbp-card bbp-warn" ng-if="s.cityBus.local.error">{{s.cityBus.local.error}}</div>
        <div class="bbp-card" ng-if="s.cityBus.local.preview">
          <div><span class="bbp-badge" style="background:#7a5cf0">L</span><b>{{s.cityBus.local.preview.routeName}}</b></div>
          <div class="row"><span>Distance</span><b>≈ {{s.cityBus.local.preview.distanceKm | number:1}} km</b></div>
          <div class="row"><span>Stops</span><b>{{s.cityBus.local.preview.nStops}}</b></div>
          <div class="muted small">{{s.cityBus.local.preview.description}}</div>
          <div class="bq-attr" ng-if="s.cityBus.local.realStops">Bus stops © OpenStreetMap contributors (via the BusQuest helper)</div>
          <div class="bbp-warn small" ng-if="s.cityBus.local.stale">You changed the distance: generate again (or Start makes a new one).</div>
        </div>
        <div ng-if="s.cityBus.local.preview">
          <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startLocal('drive')">🚗 Start here (drive to the first stop)</button>
          <button class="bbp-btn" ng-disabled="!s.earthOk" ng-click="startLocal('spawn')">🚌 Spawn bus at first stop</button>
        </div>
      </div>
      <div ng-if="!s.location || s.location.cityInside || ui.showRemoteCity">
      <div class="bbp-card" ng-if="!s.earthOk"><div class="bbp-warn">{{s.earthMsg}}</div></div>

      <div class="bbp-sub">1 · City / area</div>
      <div class="bbp-chips">
        <div class="bbp-chip" ng-repeat="c in s.cityBus.cities" ng-if="c.inside || !s.cityBus.away || ui.showRemoteCity" ng-class="{sel: s.cityBus.cityId==c.id}"
             ng-click="selectCity(c.id)">{{c.nearby ? '🚌 ' : ''}}{{c.name}} <small>{{c.area}}</small></div>
      </div>
      <div class="bq-attr" ng-if="s.cityBus.isNearby && s.cityBus.nearby.source!='entur'">Bus lines © OpenStreetMap contributors (Overpass API, via the BusQuest helper). Stops in the order mapped; check the GPS.</div>
      <div class="bq-attr" ng-if="s.cityBus.isNearby && s.cityBus.nearby.source=='entur'">Bus lines: Entur (Norway’s national public transport data, NLOD licence), via the BusQuest helper. OpenStreetMap had no bus routes here. Stops in timetable order; check the GPS.</div>

      <div class="bbp-sub">2 · Line</div>
      <div class="bbp-lines">
        <div class="bbp-line" ng-class="{sel: s.cityBus.routeId=='random'}" ng-click="selectLine('random')">
          <span class="bbp-badge" style="background:#444">?</span><span>Random line</span>
        </div>
        <div class="bbp-line col" ng-repeat="r in s.cityBus.routes" ng-class="{sel: s.cityBus.routeId==r.id}" ng-click="selectLine(r.id)">
          <div><span class="bbp-badge" ng-style="{background:r.color}">{{r.ref}}</span><b>{{r.from}} → {{r.destination}}</b></div>
          <div class="muted small" ng-if="s.cityBus.routeId==r.id">{{r.description}}</div>
          <div class="muted small" ng-if="s.cityBus.routeId!=r.id">{{r.nStops}} stops · about {{r.lengthKm | number:0}} km one way</div>
        </div>
      </div>

      ${bbpDistanceBlock('city').replace('>Distance<', '>3 · Distance<')}

      <div class="bbp-sub">4 · Your route</div>
      <div class="bbp-card" ng-if="s.cityBus.preview">
        <div><span class="bbp-badge" ng-style="{background: s.cityBus.preview.color}">{{s.cityBus.preview.ref}}</span><b>{{s.cityBus.preview.routeName}}</b></div>
        <div class="row"><span>First stop</span><b>{{s.cityBus.preview.start}}</b></div>
        <div class="row"><span>Destination</span><b>{{s.cityBus.preview.destination}}</b></div>
        <div class="row"><span>Stops</span><b>{{s.cityBus.preview.nStops}}</b></div>
        <div class="row"><span>Distance</span><b>≈ {{s.cityBus.preview.distanceKm | number:1}} km</b></div>
        <div class="muted small">{{s.cityBus.preview.description}}</div>
      </div>
      <div class="bbp-card" ng-if="!s.cityBus.preview">
        <div class="muted">Random line: picked when you start. Distance ≈ {{s.distance.city.km}} km.</div>
      </div>
      <div class="bbp-sub">5 · How do you start?</div>
      <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startCity('spawn')">🚌 Spawn bus at first stop</button>
      <button class="bbp-btn" ng-disabled="!s.earthOk || (s.location && !s.location.cityInside)" ng-click="startCity('drive')">🚗 Drive there yourself</button>
      <div class="muted small">Drive there yourself: keep the vehicle you are in now and follow the GPS to the first stop. Spawn bus: teleport to the first stop with the bus ({{s.settings.busModel}}).</div>
      </div>
    </div>

    <!-- Bus Tour: 1 start · 2 direction or destination · 3 distance · 4 generate · start -->
    <div ng-if="ui.tab=='home' && ui.screen=='tour'">
      <div class="bbp-head"><span class="bbp-back" ng-click="go('menu')">‹</span>Bus Tour <small>{{tk()=='scenic' ? 'Scenic' : ((tk()=='regional' || tk()=='sights') ? (s.location.label || '') : s.tour.startName)}}</small></div>
      <div class="bbp-card" ng-if="!s.earthOk"><div class="bbp-warn">{{s.earthMsg}}</div></div>
      <div class="bbp-chips">
        <div class="bbp-chip" ng-class="{sel: tk()=='regional'}" ng-click="ui.tourKind='regional'">🗺️ Regional (anywhere)</div>
        <div class="bbp-chip" ng-if="!s.location || !s.location.isEarth || s.location.tourInside || tk()=='regular'" ng-class="{sel: tk()=='regular'}" ng-click="ui.tourKind='regular'">🛣️ Tour network</div>
        <div class="bbp-chip" ng-class="{sel: tk()=='sights'}" ng-click="ui.tourKind='sights'">📸 Sightseeing (anywhere)</div>
        <div class="bbp-chip" ng-class="{sel: tk()=='scenic'}" ng-click="ui.tourKind='scenic'; scenicHereLoad(false)">🏞️ Scenic<small ng-if="!unlockOpen('Scenic Tours')"> 🔒 Lv 3</small></div>
      </div>

      ${bbpBusPicker('tour')}

      <label class="bbp-card bbp-vip row" ng-if="s.career">
        <span>⭐ VIP charter <small class="muted">{{vipOpen() ? 'more XP; VIP passengers notice every bump (reputation counts 1.5×)' : 'unlocks at level 20 with 600+ reputation'}}</small></span>
        <input type="checkbox" ng-disabled="!vipOpen()" ng-model="s.settings.vipCharter" ng-change="set('vipCharter', s.settings.vipCharter)">
      </label>

      <!-- Regional tour: real towns around you (OpenStreetMap), chained to your distance -->
      <div ng-if="tk()=='regional'">
        <div class="bbp-card bbp-warn" ng-if="s.location && !s.location.isEarth">Regional tours use real towns: load the BeamNG.Earth map. On this map, use City Bus › Local route.</div>
        <div ng-if="!s.location || s.location.isEarth">
          <div class="muted small">An intercity tour between real towns around you. BeamNG.Earth's GPS guides you on real roads; stop in each town centre.<span ng-if="s.helper.state!='ready'"> Without the BusQuest helper only towns with 30 000+ people are known.</span></div>
          <div class="bbp-sub">Direction</div>
          <div class="bbp-chips">
            <div class="bbp-chip" ng-repeat="d in ['any','N','NE','E','SE','S','SW','W','NW']" ng-class="{sel: s.tour.regional.dir==d}" ng-click="luaRefresh('regionalSelect(&quot;dir&quot;, &quot;' + d + '&quot;)')">{{d=='any' ? 'Any' : d}}</div>
          </div>
          ${bbpDistanceBlock('tour')}
          <button class="bbp-btn" ng-disabled="s.tour.regional.loading || !s.location.lat" ng-click="luaRefresh('regionalLoad()')">{{s.tour.regional.loading ? '🌍 Finding towns around you…' : (s.tour.regional.preview ? 'Generate another regional tour' : 'Generate regional tour')}}</button>
          <div class="bbp-card bbp-warn" ng-if="s.tour.regional.error">{{s.tour.regional.error}}</div>
          <div class="bbp-card" ng-if="s.tour.regional.preview">
            <div><span class="bbp-badge" style="background:#c0702a">R</span><b>{{s.tour.regional.preview.routeName}}</b></div>
            <div class="row"><span>Stops</span><b>{{s.tour.regional.preview.nStops}}</b></div>
            <div class="row"><span>Distance</span><b>≈ {{s.tour.regional.preview.distanceKm | number:0}} km (estimated)</b></div>
            <div class="muted small">{{s.tour.regional.preview.stopNames.join(' → ')}}</div>
            <div class="bbp-warn small" ng-if="s.tour.regional.stale">You changed the distance: generate again.</div>
            <div class="bq-attr">{{s.tour.regional.source=='bundled' ? 'Towns: Natural Earth (bundled, 30 000+ people)' : 'Towns © OpenStreetMap contributors (Overpass API, via the BusQuest helper)'}}</div>
          </div>
          <div ng-if="s.tour.regional.preview">
            <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startRegional('drive')">🚗 Start here (drive to the first stop)</button>
            <button class="bbp-btn" ng-disabled="!s.earthOk" ng-click="startRegional('spawn')">🚌 Spawn bus at first stop</button>
          </div>
        </div>
      </div>

      <div ng-if="tk()=='regular' || (tk()=='scenic' && (!s.location || !s.location.isEarth || s.location.tourInside || ui.showRemoteTour))">
      <div class="bbp-card bbp-away" ng-if="s.location && !s.location.tourInside">
        <div><b>No tour routes here</b> <small class="muted">📍 {{s.location.label}}</small></div>
        <div class="muted small">The tour and scenic routes are in {{s.location.tourRegion || 'the tour network'}}{{s.location.tourCountry ? ', ' + s.location.tourCountry : ''}}<span ng-if="s.location.onEarth && s.location.tourKm != null"> · {{s.location.tourKm | number:0}} km away</span>.</div>
        <div class="muted small" ng-if="!s.location.onEarth">They need the BeamNG.Earth map.</div>
        <button class="bbp-mini-btn" ng-if="s.location.onEarth && !ui.showRemoteTour" ng-click="ui.showRemoteTour=true">Show them anyway (Spawn bus teleports you there)</button>
      </div>
      <div ng-if="!s.location || s.location.tourInside || ui.showRemoteTour">

      <!-- Scenic tour: fixed sightseeing routes, tourists, drive-through viewpoints -->
      <div ng-if="tk()=='scenic'">
        <div class="bbp-card" ng-if="s.scenic && !s.scenic.mapOk"><div class="bbp-warn">Scenic tours use real places in Nordland, Norway: load the BeamNG.Earth map.</div></div>
        <div class="bbp-card" ng-if="!s.scenic || !s.scenic.list.length"><div class="muted">No scenic routes loaded.</div></div>
        <div class="bbp-sub" ng-if="s.scenic.list.length">1 · Choose a scenic route</div>
        <div class="bbp-mode" ng-repeat="r in s.scenic.list" ng-class="{sel: s.scenic.id==r.id}" ng-click="scenicSel(r.id)">
          <span class="bbp-mode-icon">🏞️</span>
          <span class="bbp-mode-txt"><b>{{r.name}}</b><small>{{r.start}} → {{r.finish}} · {{r.km | number:0}} km · {{r.nViews}} viewpoint{{r.nViews==1 ? '' : 's'}}</small></span>
          <span class="bbp-chev">{{s.scenic.id==r.id ? '✓' : ''}}</span>
        </div>
        <div class="bbp-card" ng-if="s.scenic.selected">
          <div><span class="bbp-badge" style="background:#2e9e6a">S</span><b>{{s.scenic.selected.name}}</b></div>
          <div class="row"><span>Start</span><b>{{s.scenic.selected.start}}</b></div>
          <div class="row"><span>Destination</span><b>{{s.scenic.selected.finish}}</b></div>
          <div class="row"><span>Distance</span><b>≈ {{s.scenic.selected.km | number:1}} km</b></div>
          <div class="muted small">{{s.scenic.selected.description}}</div>
          <div class="muted small">Tourists board at the start. Drive through the viewpoints (no stopping), let everyone off at the destination. Pay: fares + {{10}} kr per km, plus your rating bonus.</div>
        </div>
        <div ng-if="s.scenic.selected">
          <div class="bbp-sub">2 · How do you start?</div>
          <button class="bbp-btn primary" ng-disabled="!s.earthOk || !s.scenic.mapOk" ng-click="startScenic('spawn')">🚌 Spawn bus at first stop</button>
          <button class="bbp-btn" ng-disabled="!s.earthOk || !s.scenic.mapOk || (s.location && !s.location.tourInside)" ng-click="startScenic('drive')">🚗 Drive there yourself</button>
        </div>
      </div>

      <div ng-if="tk()=='regular'">

      <div class="bbp-sub">1 · Starting town</div>
      <div class="bbp-chips">
        <div class="bbp-chip" ng-repeat="t in s.tour.towns" ng-class="{sel: s.tour.startId==t.id}"
             ng-click="tourSel('start', t.id)" title="Starts at {{t.startName}} ({{t.startLabel}})">{{t.name}}</div>
      </div>

      <div class="muted small" ng-repeat="t in s.tour.towns" ng-if="t.id==s.tour.startId">Bus starts at {{t.startName}} ({{t.startLabel}})</div>
      <div class="bbp-sub">2 · Where to</div>
      <div class="bbp-seg">
        <div ng-class="{sel: s.tour.mode=='direction'}" ng-click="tourSel('mode', 'direction')">Direction</div>
        <div ng-class="{sel: s.tour.mode=='destination'}" ng-click="tourSel('mode', 'destination')">Destination</div>
      </div>
      <div ng-if="s.tour.mode=='direction'">
        <div class="bbp-compass">
          <button class="bbp-dir" ng-repeat="d in s.tour.dirList" ng-class="{sel: s.tour.dir==d.id, off: !s.tour.directions[d.id].available}"
                  ng-click="tourSel('dir', d.id)">
            <b>{{d.id}}</b><small>{{d.name}}</small>
            <small ng-if="s.tour.directions[d.id].available">up to {{s.tour.directions[d.id].maxKm | number:0}} km</small>
            <small ng-if="!s.tour.directions[d.id].available">no roads</small>
          </button>
        </div>
      </div>
      <div class="bbp-lines" ng-if="s.tour.mode=='destination'">
        <div class="bbp-line" ng-repeat="d in s.tour.destinations" ng-class="{sel: s.tour.destId==d.id}" ng-click="tourSel('dest', d.id)">
          <span class="bbp-km-tag">{{d.km | number:0}} km</span><b>{{d.name}}</b>
        </div>
        <label class="row bbp-rt"><span>Return trip (there and back)</span>
          <input type="checkbox" ng-model="s.tour.roundTrip" ng-change="tourSel('roundTrip', s.tour.roundTrip)"></label>
      </div>

      ${bbpDistanceBlock('tour').replace('>Distance<', '>3 · Distance<')}

      <button class="bbp-btn" ng-click="generateTour()">4 · Generate route</button>

      <div class="bbp-card" ng-if="s.tour.result && !s.tour.result.ok">
        <div class="bbp-warn">{{s.tour.result.reason}}</div>
      </div>
      <div class="bbp-card" ng-if="s.tour.result.plan">
        <div><span class="bbp-badge" style="background:#7b4fd6">T</span><b>{{s.tour.result.plan.routeName}}</b></div>
        <div class="row"><span>Start</span><b>{{s.tour.result.plan.spawnName}}</b></div>
        <div class="muted small right">{{s.tour.result.plan.spawnLabel}}</div>
        <div class="row" ng-if="s.tour.result.plan.turnaround"><span>Turn at</span><b>{{s.tour.result.plan.turnaround}}</b></div>
        <div class="row"><span>Destination</span><b>{{s.tour.result.plan.endName}}</b></div>
        <div class="row"><span>Stops</span><b>{{s.tour.result.plan.nStops}}</b></div>
        <div class="row"><span>Distance by road</span><b>{{s.tour.result.plan.distanceKm | number:0}} km</b></div>
        <div class="muted small">{{s.tour.result.plan.stopNames.join(' · ')}}</div>
      </div>
      <div class="bbp-note" ng-repeat="n in s.tour.result.notes">{{n}}</div>
      <div class="bbp-sub" ng-if="s.tour.result.alternatives.length">Alternatives</div>
      <div class="bbp-line" ng-repeat="a in s.tour.result.alternatives" ng-click="useAlt(a.i)">
        <span class="bbp-badge" style="background:#444">↻</span><span>{{a.label}}</span>
      </div>
      <div ng-if="s.tour.result.plan">
        <button class="bbp-btn primary" ng-disabled="!s.earthOk" ng-click="startTour('spawn')">🚌 Spawn bus at first stop</button>
        <button class="bbp-btn" ng-disabled="!s.earthOk || (s.location && !s.location.tourInside)" ng-click="startTour('drive')">🚗 Drive there yourself</button>
        <div class="muted small">Drive there yourself: keep the vehicle you are in now and follow the GPS to {{s.tour.result.plan.spawnName}}. Spawn bus: teleport there with the bus.</div>
      </div>
      </div>
      </div>
      </div>
    </div>

    <!-- Bus Challenge: real-world difficult roads -->
    <div ng-if="ui.tab=='home' && ui.screen=='challenge'">
      <div class="bbp-head"><span class="bbp-back" ng-click="go('menu')">‹</span>Bus Challenge</div>
      <div class="bbp-card" ng-if="!s.earthOk"><div class="bbp-warn">{{s.earthMsg}}</div></div>
      <div class="bbp-card" ng-if="s.challenge.map && !s.challenge.map.earth">
        <div class="bbp-warn">Map: {{s.challenge.map.level}}. The real-world roads need BeamNG.Earth.</div>
      </div>

      <div class="bbp-sub">1 · Challenge type</div>
      <div class="bbp-chips">
        <div class="bbp-chip" ng-repeat="t in s.challenge.types" ng-class="{sel: s.challenge.type==t.id}" ng-click="chSel('type', t.id)">{{t.name}}</div>
      </div>
      <div class="bbp-seg">
        <div ng-class="{sel: !s.challenge.nearOnly}" ng-click="chSel('nearOnly', false)">Anywhere in the world</div>
        <div ng-class="{sel: s.challenge.nearOnly}" ng-click="chSel('nearOnly', true)">Near me ({{s.challenge.nearKm}} km)</div>
      </div>

      ${bbpDistanceBlock('challenge').replace('>Distance<', '>2 · Distance<')}

      <button class="bbp-btn" ng-click="generateChallenge(false)">3 · Generate challenge</button>

      <div class="bbp-card" ng-if="s.challenge.result && !s.challenge.result.ok"><div class="bbp-warn">{{s.challenge.result.reason}}</div></div>
      <div class="bbp-card bbp-chal" ng-if="s.challenge.result.plan">
        <div class="bbp-chal-name">{{s.challenge.result.plan.routeName}}</div>
        <div class="muted small">{{s.challenge.result.plan.realRoad ? 'Real road' : 'Real-World Inspired'}} · {{s.challenge.result.plan.road}} · {{s.challenge.result.plan.region}}</div>
        <div class="row"><span>Country</span><b>{{s.challenge.result.plan.country}}</b></div>
        <div class="row"><span>Difficulty</span><b class="bbp-diffv">{{s.challenge.result.plan.difficulty}}/10 · {{s.challenge.result.plan.label}}</b></div>
        <div class="row" ng-if="s.challenge.result.plan.types.length"><span>Type</span><b>{{s.challenge.result.plan.types.join(', ')}}</b></div>
        <div class="row"><span>Distance</span><b>{{s.challenge.result.plan.distanceKm | number:1}} km</b></div>
        <div class="row"><span>Start</span><b>{{s.challenge.result.plan.start}}</b></div>
        <div class="row"><span>Destination</span><b>{{s.challenge.result.plan.destination}}</b></div>
        <div class="bbp-sub">Why it is hard</div>
        <ul class="bbp-why"><li ng-repeat="r in s.challenge.result.plan.reasons">{{r}}</li></ul>
        <div class="muted small">{{s.challenge.result.plan.description}}</div>
        <div class="muted small" ng-if="s.challenge.result.plan.busSuitability">Buses: {{s.challenge.result.plan.busSuitability}}</div>
        <div class="muted small bbp-src">Source: {{s.challenge.result.plan.source}}</div>
      </div>
      <div class="bbp-note" ng-repeat="n in s.challenge.result.notes">{{n}}</div>
      <button class="bbp-btn primary" ng-if="s.challenge.result.plan" ng-disabled="!s.earthOk" ng-click="startChallenge()">Start challenge</button>
      <button class="bbp-btn" ng-if="s.challenge.result.plan" ng-click="generateChallenge(true)">Another challenge</button>

      <div class="bbp-sub">Real-world challenge roads</div>
      <div class="muted small" ng-if="s.challenge.nearOnly && !s.challenge.hasPos">Your position is not known (BeamNG.Earth needed), so no road counts as near.</div>
      <div class="bbp-line col" ng-repeat="c in s.challenge.list" ng-if="!s.challenge.nearOnly || (c.distKm != null && c.distKm <= s.challenge.nearKm)"
           ng-class="{sel: s.challenge.result.plan.id==c.id, off: c.availability!='available'}"
           ng-click="c.availability=='available' || c.availability=='rejected' ? pickChallenge(c.id) : null">
        <div><b>{{c.name}}</b> <small class="muted">{{c.country}}<span ng-if="c.distKm != null"> · {{c.distKm | number:0}} km from you</span></small></div>
        <div class="muted small" ng-if="c.availability!='unverified'">{{c.difficulty}}/10 {{c.label}} · {{c.km | number:0}} km<span ng-if="c.typeNames.length"> · {{c.typeNames.join(', ')}}</span></div>
        <div class="bbp-warn small" ng-if="c.availability!='available'">{{c.why}}</div>
      </div>
    </div>

    <div ng-if="ui.tab=='stats'">
      <div class="bbp-title">Career</div>
      <div class="bbp-card">
        <div class="row"><span>Jobs completed</span><b>{{s.stats.jobs}}</b></div>
        <div class="row"><span>Challenges completed</span><b>{{s.stats.challenges || 0}}</b></div>
        <div class="row"><span>Stops served</span><b>{{s.stats.stops}}</b></div>
        <div class="row"><span>Passengers</span><b>{{s.stats.passengers}}</b></div>
        <div class="row"><span>Distance</span><b>{{s.stats.distanceKm | number:1}} km</b></div>
        <div class="row"><span>Best rating</span><b>{{stars(s.stats.bestRating)}}</b></div>
        <div class="row"><span>Scenic tours</span><b>{{s.stats.scenicTours || 0}}</b></div>
        <div class="row"><span>Total earned</span><b class="good">{{s.stats.earnings | number:0}} kr</b></div>
      </div>
      <div class="bbp-sub" ng-if="s.achievements">Achievements · {{s.achievements.done}} of {{s.achievements.total}}</div>
      <div class="bbp-card bbp-ach" ng-repeat="a in s.achievements.list" ng-class="{done: a.unlocked}">
        <div class="bbp-ctl-top"><b>{{a.unlocked ? '🏆' : '🔒'}} {{a.name}}</b><small>+{{a.reward}} kr</small></div>
        <div class="muted small">{{a.desc}}</div>
        <div class="bbp-bar" ng-if="!a.unlocked"><div ng-style="{width: (100 * a.value / a.goal) + '%'}"></div></div>
        <div class="muted small" ng-if="!a.unlocked">{{a.progressText || ((a.value | number:0) + ' / ' + a.goal)}}<span ng-if="a.needsDamage"> · counted only when the game reports vehicle damage</span></div>
        <div class="muted small" ng-if="a.unlocked">Unlocked {{a.at}}</div>
      </div>
    </div>

    <div ng-if="ui.tab=='settings'">
      <div class="bbp-title">Settings</div>
      <div class="bbp-card">
        <label class="row"><span>Bus Challenge: teleport to start</span>
          <input type="checkbox" ng-model="s.settings.teleportToStart" ng-change="set('teleportToStart', s.settings.teleportToStart)"></label>
        <label class="row"><span>Stop markers</span>
          <input type="checkbox" ng-model="s.settings.drawMarkers" ng-change="set('drawMarkers', s.settings.drawMarkers)"></label>
        <label class="row"><span>Door procedure at stops</span>
          <input type="checkbox" ng-model="s.settings.doorProcedure" ng-change="set('doorProcedure', s.settings.doorProcedure)"></label>
        <label class="row"><span>Show passengers in the seats <small class="muted">(real weight, BeamNG 0.40+)</small></span>
          <input type="checkbox" ng-model="s.settings.seatPassengers" ng-change="set('seatPassengers', s.settings.seatPassengers)"></label>
        <label class="row"><span>Destination sign shows the line <small class="muted">(number + name on the bus's own sign)</small></span>
          <input type="checkbox" ng-model="s.settings.busSign" ng-change="set('busSign', s.settings.busSign)"></label>
        <label class="row"><span>Next bus keeps my paint and plates <small class="muted">(the look you gave the last bus)</small></span>
          <input type="checkbox" ng-model="s.settings.keepBusLook" ng-change="set('keepBusLook', s.settings.keepBusLook)"></label>
        <div class="row" ng-if="s.busLookSaved"><span class="muted">A bus look is saved.</span>
          <button class="bbp-btn" ng-click="lua('busQuest.forgetBusLook(); busQuest.requestState()')">Forget it</button></div>
        <label class="row"><span>Stops on my side of the road <small class="muted">(moves stops mapped across the road)</small></span>
          <input type="checkbox" ng-model="s.settings.stopSide" ng-change="set('stopSide', s.settings.stopSide)"></label>
        <div ng-if="s.wayline.installed">
          <label class="row"><span>WayLine signs &amp; announcements <small class="muted">(line, destination, stops)</small></span>
            <input type="checkbox" ng-model="s.settings.wayline" ng-change="set('wayline', s.settings.wayline)"></label>
          <label class="row"><span>Use the "City (WayLine)" bus <small class="muted">(normal city bus, WayLine signs fitted)</small></span>
            <input type="checkbox" ng-model="s.settings.waylineBus" ng-change="set('waylineBus', s.settings.waylineBus)"></label>
          <div class="muted small">WayLine is a separate mod by Sanedish. Open the WayLine app (UI Apps) for its voice announcements. Applies to the next job.</div>
        </div>
        <div class="row"><span>Passenger system</span></div>
        <div class="bbp-chips">
          <div class="bbp-chip" ng-class="{sel: s.settings.passengerMode!='ticketed'}" ng-click="set('passengerMode', 'classic')">Default</div>
          <div class="bbp-chip" ng-class="{sel: s.settings.passengerMode=='ticketed'}" ng-click="set('passengerMode', 'ticketed')">Realistic tickets</div>
        </div>
        <div class="muted small" ng-if="s.settings.passengerMode!='ticketed'">Passengers get on and off by themselves, as always.</div>
        <div class="muted small" ng-if="s.settings.passengerMode=='ticketed'">City Bus and Bus Tour: every passenger asks for a stop, you issue the ticket in the <b>BusQuest Ticket Machine</b> app (add it from UI Apps), one passenger at a time, and they get off at that stop. Uses the door procedure. Starts with your next job<span ng-if="s.job"> (this job keeps its system)</span>.</div>
        <div class="row"><span>Passenger boarding time</span></div>
        <div class="bbp-chips">
          <div class="bbp-chip" ng-class="{sel: s.settings.boardingSpeed=='normal'}" ng-click="set('boardingSpeed', 'normal')">Realistic</div>
          <div class="bbp-chip" ng-class="{sel: s.settings.boardingSpeed=='fast'}" ng-click="set('boardingSpeed', 'fast')">Fast</div>
          <div class="bbp-chip" ng-class="{sel: s.settings.boardingSpeed=='instant'}" ng-click="set('boardingSpeed', 'instant')">Instant</div>
        </div>
        <label class="row"><span>Parking brake while doors are open</span>
          <input type="checkbox" ng-model="s.settings.doorBrake" ng-change="set('doorBrake', s.settings.doorBrake)"></label>
        <label class="row"><span>Flip spawn heading</span>
          <input type="checkbox" ng-model="s.settings.flipSpawnHeading" ng-change="set('flipSpawnHeading', s.settings.flipSpawnHeading)"></label>
        <div class="muted small">Teleport off: the job starts at the stop on the line nearest to you.</div>
      </div>
      <div class="bbp-sub">Bus</div>
      ${bbpBusPicker('settings')}
      <div class="muted small" ng-if="!s.tourBus || !s.tourBus.list.length">Only the normal BeamNG bus is available.</div>
      <div class="bbp-sub">Passenger capacity</div>
      <div class="bbp-card">
        <div class="muted small">Bus model: <b>{{s.passengers.model}}</b> · {{s.passengers.source=='yours' ? 'your setting' : (s.passengers.source=='bus file' ? 'bus file' : 'default')}}</div>
        <div class="bbp-cap">
          <button class="bbp-mini-btn" ng-click="cap(-5)">−5</button>
          <button class="bbp-mini-btn" ng-click="cap(-1)">−1</button>
          <b>{{s.passengers.capacity}}</b>
          <button class="bbp-mini-btn" ng-click="cap(1)">+1</button>
          <button class="bbp-mini-btn" ng-click="cap(5)">+5</button>
        </div>
        <button class="bbp-btn" ng-click="lua('busQuest.resetCapacity(); busQuest.requestState()')">Reset capacity</button>
        <div class="muted small">BeamNG has no seat count to read, so set the number of passengers this bus can carry (seated + standing).</div>
      </div>
      <div class="bbp-sub">Bus controls</div>
      <div class="bbp-card" ng-if="!s.controls.model"><div class="muted">Get in a bus to set up its controls.</div></div>
      <div class="bbp-card" ng-if="s.controls.model">
        <div class="muted small">Bus model: <b>{{s.controls.model}}</b> · {{s.controls.nActions}} vehicle controls · {{s.controls.nDoorActions}} door controls · {{s.controls.nBound}} on your keys</div>
        <div class="bbp-warn" ng-if="!s.controls.nActions">No vehicle controls found for this bus. Press "Rescan" while sitting in it.</div>
        <div class="bbp-ctl" ng-repeat="st in ['open','close']">
          <div class="bbp-ctl-top"><b>{{s.controls.steps[st].label}}</b>
            <small>{{s.controls.steps[st].source=='yours' ? 'your choice' : (s.controls.steps[st].source=='config' ? 'bus file' : 'automatic')}}</small></div>
          <div class="muted small" ng-if="s.controls.steps[st].simulated">No control: simulated</div>
          <div class="bbp-ctl-cur" ng-repeat="it in s.controls.steps[st].items"><b>🚪 {{nice(it)}}</b><small ng-if="it.keys"> [{{it.keys}}]</small></div>
          <div class="bbp-ctl-btns">
            <button class="bbp-mini-btn" ng-click="lua('busQuest.testControl(&quot;' + st + '&quot;)')">Test</button>
            <button class="bbp-mini-btn" ng-click="ui.pick = (ui.pick==st ? null : st); ui.pickAll = false">{{ui.pick==st ? 'Close list' : 'Choose…'}}</button>
          </div>
          <!-- selector: the bus's own input actions (same list as Options › Controls) -->
          <div class="bbp-picker" ng-if="ui.pick==st">
            <label class="row small"><span>Use the same action for Open and Close (door toggle)</span>
              <input type="checkbox" ng-model="ui.pickBoth"></label>
            <div class="bbp-pick" ng-repeat="a in s.controls.actions | filter:pickFilter" ng-click="ctlSet(st, a.id)"
              ng-class="{sel: isSel(st, a.id)}">
              <b>{{a.door ? '🚪 ' : ''}}{{nice(a)}}</b><small ng-if="a.keys"> [{{a.keys}}]</small><small class="bbp-pick-other" ng-if="!a.own"> · other vehicles</small>
            </div>
            <div class="muted small" ng-if="!(s.controls.actions | filter:pickFilter).length">No door controls found for this bus — tap "Show all controls".</div>
            <button class="bbp-mini-btn" ng-click="ui.pickAll = !ui.pickAll">{{ui.pickAll ? 'Only door controls' : 'Show all controls (' + s.controls.actions.length + ')'}}</button>
            <div class="bbp-ctl-btns">
              <button class="bbp-mini-btn" ng-click="ctlSet(st, 'auto')">Automatic</button>
              <button class="bbp-mini-btn" ng-click="ctlSet(st, 'none')">No control (simulate)</button>
            </div>
          </div>
        </div>
        <div class="muted small" ng-if="s.controls.sameAction">Open and Close use the same action: press once to open, once more to close.</div>
        <div class="bbp-ctl-btns">
          <button class="bbp-mini-btn" ng-click="ctlReset()">Reset to automatic</button>
          <button class="bbp-mini-btn" ng-click="luaRefresh('rescanControls()')">Rescan</button>
        </div>
        <div class="muted small">The list shows this bus's own controls from Options › Controls (key in [brackets]). Pick its door action, press "Test" and watch the doors. Choices are saved per bus model.</div>
      </div>
      <div class="bbp-sub">BusQuest helper</div>
      <div class="bbp-card">
        <div class="row"><span>Status</span><b>{{s.helper.state=='ready' ? '✓ running (v' + s.helper.version + ')' : 'not running'}}</b></div>
        <div class="bbp-warn small" ng-if="s.helper.state=='ready' && s.helper.version == '1.0.0'">Out of date: replace busquest_helper.py with the one from this BusQuest download (1.0.1 finds far more bus lines).</div>
        <div class="muted small">The helper is a small companion program for BeamNG.Earth (Add-ons page). With it, BusQuest searches every town in the world and loads real bus lines, towns and sights from OpenStreetMap. Without it, BusQuest uses its bundled town list and the game's own data. Port {{s.helper.port || 47830}}.</div>
      </div>
      <button class="bbp-btn danger" ng-click="ui.confirmReset ? (lua('busQuest.resetStats(); busQuest.requestState()') || (ui.confirmReset = false)) : (ui.confirmReset = true)">{{ui.confirmReset ? 'Tap again to reset the career stats' : 'Reset career stats'}}</button>
      <div class="muted small" ng-if="ui.confirmReset">This only clears the stats counters (jobs, km, money). Your level, XP, reputation and achievements are not touched. <span class="bbp-link" ng-click="ui.confirmReset = false">Cancel</span></div>
      <div class="muted small center">BusQuest: Tours, Routes &amp; Challenges · by Shadow · v{{s.version}}</div>
    </div>
  </div>

  <div class="bbp-dock" ng-if="!s.job && !s.summary">
    <div ng-class="{on: ui.tab=='home'}" ng-click="homeTab()">🚌<small>Jobs</small></div>
    <div ng-class="{on: ui.tab=='stats'}" ng-click="ui.tab='stats'">📊<small>Career</small></div>
    <div ng-class="{on: ui.tab=='settings'}" ng-click="ui.tab='settings'">⚙️<small>Settings</small></div>
  </div>
 </div>
</div>`,
    replace: true,
    restrict: 'EA',
    link: function (scope) {
      scope.s = { routes: [], stats: {}, settings: {} };
      var CLOSED_KEY = 'busQuestPhone.closed';
      function loadClosed() { try { return localStorage.getItem(CLOSED_KEY) === '1'; } catch (e) { return false; } }
      function saveClosed(v) { try { localStorage.setItem(CLOSED_KEY, v ? '1' : '0'); } catch (e) {} }

      scope.ui = { tab: 'home', screen: 'menu', closed: loadClosed(), pickBoth: true };
      scope.sel = { route: 'random' };

      // menu navigation (UI only, no game state changes)
      scope.go = function (screen) { scope.ui.tab = 'home'; scope.ui.screen = screen; };
      scope.homeTab = function () {
        if (scope.ui.tab === 'home') scope.ui.screen = 'menu'; // tap Jobs again = back to main menu
        scope.ui.tab = 'home';
      };
      // closing only hides the phone; a running job keeps going
      scope.closePhone = function () { scope.ui.closed = true; saveClosed(true); };
      scope.openPhone = function () { scope.ui.closed = false; saveClosed(false); };

      scope.lua = function (cmd) { bngApi.engineLua(cmd); };
      scope.start = function (id) {
        bngApi.engineLua('busQuest.startJob(' + JSON.stringify(String(id)) + ')');
      };
      scope.set = function (k, v) {
        var val = typeof v === 'string' ? JSON.stringify(v) : (v ? 'true' : 'false');
        bngApi.engineLua('busQuest.setSetting(' + JSON.stringify(k) + ', ' + val + '); busQuest.requestState()');
      };
      // ---- distance selection (rules come from Lua: s.distance) ----
      scope.km = {};
      function dist(mode) { return scope.s.distance && scope.s.distance[mode]; }
      function catById(id) {
        var cats = (scope.s.distance && scope.s.distance.categories) || [];
        return cats.find(function (c) { return c.id === id; });
      }
      function sendDist(call) {
        bngApi.engineLua('busQuest_distance.' + call + '; busQuest.requestState()');
      }
      scope.setCat = function (mode, id) {
        var d = dist(mode), c = catById(id);
        if (!d || !c) return;
        d.category = id; d.min = c.min; d.max = c.max; d.name = c.name; d.label = c.label;
        d.km = Math.max(c.min, Math.min(c.max, d.km));   // same rule as Lua: keep or move to nearest edge
        scope.km[mode] = String(d.km); scope.km['err_' + mode] = '';
        sendDist('setCategory(' + JSON.stringify(mode) + ', ' + JSON.stringify(id) + ')');
      };
      scope.stepKm = function (mode, delta) {
        var d = dist(mode);
        if (!d) return;
        d.km = Math.max(d.min, Math.min(d.max, d.km + delta));
        scope.km[mode] = String(d.km); scope.km['err_' + mode] = '';
        sendDist('step(' + JSON.stringify(mode) + ', ' + delta + ')');
      };
      scope.commitKm = function (mode) {
        scope.km['edit_' + mode] = false;
        var d = dist(mode);
        if (!d) return;
        var txt = String(scope.km[mode] == null ? '' : scope.km[mode]).trim();
        var err = '';
        if (!/^[0-9]+$/.test(txt)) err = 'Enter a whole number of km';
        else if (+txt < d.min || +txt > d.max) err = d.name + ' allows ' + d.min + '–' + d.max + ' km';
        if (err) {
          scope.km['err_' + mode] = err;
          scope.km[mode] = String(d.km);   // keep the previous valid value
          return;
        }
        scope.km['err_' + mode] = '';
        d.km = +txt; scope.km[mode] = String(d.km);
        sendDist('setKm(' + JSON.stringify(mode) + ', ' + d.km + ')');
      };

      // ---- City Bus selection (kept in Lua so it can build the preview) ----
      scope.selectCity = function (id) {
        if (scope.s.cityBus) scope.s.cityBus.cityId = id;
        bngApi.engineLua('busQuest.selectCity(' + JSON.stringify(id) + '); busQuest.requestState()');
      };
      scope.selectLine = function (id) {
        if (scope.s.cityBus) scope.s.cityBus.routeId = id;
        bngApi.engineLua('busQuest.selectLine(' + JSON.stringify(id) + '); busQuest.requestState()');
      };
      scope.tk = function () {   // tour kind: chosen, else regional when you are outside the tour network (sights: anywhere on Earth)
        return scope.ui.tourKind || ((scope.s.location && !scope.s.location.tourInside) ? 'regional' : 'regular');
      };
      scope.startRegional = function (how) { bngApi.engineLua('busQuest.startRegional(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.q = function (x) { return JSON.stringify(String(x)); };
      scope.tourBusName = function () {
        var t = scope.s.tourBus; if (!t) return '';
        var sel = (t.list || []).filter(function (b) { return b.selected; })[0];
        if (!sel) return 'Normal bus (' + t.normal + ')';
        return sel.name + (sel.installed ? '' : ' — not installed');
      };
      scope.rankTier = function (level) { return level >= 35 ? 4 : (level >= 20 ? 3 : (level >= 10 ? 2 : (level >= 5 ? 1 : 0))); };
      scope.xpPct = function (c) { if (!c || !c.nextLevelXp) return 100; return Math.max(0, Math.min(100, (c.after.xp - c.levelXp) / (c.nextLevelXp - c.levelXp) * 100)); };
      scope.repClass = function (r) { return r >= 750 ? 'exc' : (r >= 600 ? 'good' : (r >= 400 ? 'ok' : (r >= 200 ? 'avg' : 'poor'))); };
      scope.satLabel = function (v) { return v >= 90 ? 'Excellent' : (v >= 75 ? 'Good' : (v >= 50 ? 'Average' : (v >= 25 ? 'Poor' : 'Very poor'))); };
      scope.unlockOpen = function (name) { var u = ((scope.s.career && scope.s.career.unlocks) || []).filter(function (x) { return x.name === name; })[0]; return !u || u.open; };
      scope.vipOpen = function () { return scope.unlockOpen('VIP charters'); };
      scope.skillCats = [{ id: 'smooth', name: 'Smooth Driving' }, { id: 'punctuality', name: 'Punctuality' }, { id: 'service', name: 'Passenger Service' },
        { id: 'route', name: 'Route Discipline' }, { id: 'safety', name: 'Safety' }];
      scope.skillClass = function (v) { return v == null ? 'na' : (v >= 90 ? 'exc' : (v >= 75 ? 'good' : (v >= 60 ? 'ok' : (v >= 40 ? 'avg' : 'poor')))); };
      scope.rankLevel = function (name) { return { 'Beginner': 0, 'Learner': 1, 'Qualified Driver': 2, 'Professional Driver': 3, 'Expert Driver': 4 }[name] || 0; };
      scope.scenicHereLoad = function (force) {
        var sh = scope.s.scenicHere || {};
        if (force || (!sh.loaded && !sh.loading)) luaRefresh('loadScenicHere(' + (force ? 'true' : 'false') + ')');
      };
      scope.startScenicHere = function (how) { bngApi.engineLua('busQuest.startScenicHere(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.startSights = function (how) { bngApi.engineLua('busQuest.startSights(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.startLocal = function (how) { bngApi.engineLua('busQuest.startLocal(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.startCity = function (how) { bngApi.engineLua('busQuest.startCity(nil, nil, ' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };

      // ---- Bus Tour (selection + generation in Lua) ----
      function luaRefresh(call) { bngApi.engineLua('busQuest.' + call + '; busQuest.requestState()'); }
      scope.luaRefresh = luaRefresh;
      scope.tourSel = function (field, value) {
        var t = scope.s.tour;
        if (t) {   // instant feedback; Lua sends the real state right after
          if (field === 'start') t.startId = value;
          if (field === 'mode') t.mode = value;
          if (field === 'dir') { t.dir = value; t.mode = 'direction'; }
          if (field === 'dest') { t.destId = value; t.mode = 'destination'; }
          t.result = null;
        }
        var v = (typeof value === 'boolean') ? String(value) : JSON.stringify(value);
        luaRefresh('tourSelect(' + JSON.stringify(field) + ', ' + v + ')');
      };
      scope.generateTour = function () { luaRefresh('generateTour()'); };
      scope.useAlt = function (i) { luaRefresh('useTourAlternative(' + (+i) + ')'); };
      scope.startTour = function (how) { bngApi.engineLua('busQuest.startTour(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };

      // ---- bus stop procedure ----

      scope.busStep = function (step) { luaRefresh('busStep(' + JSON.stringify(step) + ')'); };
      // 0 stop · 1 open doors + passengers · 2 close doors
      scope.stepClass = function (i) {
        var p = scope.s.job && scope.s.job.proc;
        var reached = p ? (p.step === 'boarded' ? 2 : 1) : 0;   // steps done so far
        return { done: i < reached, cur: i === reached };
      };
      scope.anySimulated = function () {
        var st = scope.s.controls && scope.s.controls.steps;
        return !!st && ['open', 'close'].some(function (k) { return st[k] && st[k].simulated; });
      };
      scope.ctlCycle = function (step) { luaRefresh('cycleControl(' + JSON.stringify(step) + ')'); };
      scope.ctlReset = function () { scope.ui.pick = null; luaRefresh('resetControls()'); };
      scope.ctlSet = function (step, value) {
        var both = !!scope.ui.pickBoth;
        luaRefresh('setControl(' + JSON.stringify(step) + ', ' + JSON.stringify(value) + ', ' + (both ? 'true' : 'false') + ')');
        scope.ui.pick = null;
      };
      // this bus's own door controls; "Show all" adds everything (also other vehicles' doors from the shared lists)
      scope.pickFilter = function (a) {
        if (scope.ui.pickAll) return true;
        var acts = (scope.s.controls && scope.s.controls.actions) || [];
        var anyOwn = acts.some(function (x) { return x.door && x.own; });
        return a.door && (a.own || !anyOwn);
      };
      // readable control names: BeamNG's own translation when there is one, else made from the key
      // ("vehicle.interaction.doors.barn_L.toggle.title" → "Barn doors left · toggle")
      var SIDE = { fl: 'front left', fr: 'front right', rl: 'rear left', rr: 'rear right', l: 'left', r: 'right', f: 'front',
        alt: '(alternative)', fwd: 'front', rear: 'rear' };
      var tr = null;
      try { if ($injector && $injector.has('$translate')) tr = $injector.get('$translate'); } catch (e) { tr = null; }
      var niceCache = {};
      scope.nice = function (a) {
        var t = (a && (a.title || a.id)) || '';
        if (niceCache[t]) return niceCache[t];
        var out = null;
        if (tr && typeof tr.instant === 'function' && /^[\w.-]+$/.test(t)) {
          try { var x = tr.instant(t); if (x && x !== t && !/^[\w]+\.[\w.]+$/.test(x)) out = x; } catch (e) { out = null; }
        }
        if (!out && /^[\w]+(\.[\w-]+)+$/.test(t)) {
          var parts = t.replace(/\.(title|desc)$/, '').split('.');
          parts = parts.filter(function (p) { return ['ui', 'inputActions', 'vehicle', 'interaction', 'actions', 'common'].indexOf(p) < 0; });
          var words = [];
          parts.forEach(function (p) {
            p.replace(/([a-z])([A-Z])/g, '$1 $2').split('_').forEach(function (w) {
              var lw = w.toLowerCase();
              words.push(SIDE[lw] !== undefined && lw.length <= 4 && w === w.toUpperCase() || lw === 'alt' ? SIDE[lw] : lw);
            });
          });
          out = words.filter(function (w) { return !!w; }).join(' ');
          out = out.charAt(0).toUpperCase() + out.slice(1);
        }
        out = out || t;
        niceCache[t] = out;
        return out;
      };
      scope.isSel = function (st, id) {   // Lua lists can arrive as {} when empty
        var x = scope.s.controls && scope.s.controls.steps && scope.s.controls.steps[st];
        var ids = x && x.ids;
        return !!ids && (Array.isArray(ids) ? ids : Object.keys(ids).map(function (k) { return ids[k]; })).indexOf(id) >= 0;
      };
      scope.cap = function (d) { luaRefresh('changeCapacity(' + (+d) + ')'); };

      // ---- Bus Challenge ----
      scope.chSel = function (field, value) {
        if (scope.s.challenge && field === 'nearOnly') { scope.s.challenge.nearOnly = value; scope.s.challenge.result = null; }
        if (scope.s.challenge && field === 'type') { scope.s.challenge.type = value; scope.s.challenge.result = null; }
        var v = (typeof value === 'boolean') ? String(value) : JSON.stringify(value);
        luaRefresh('challengeSelect(' + JSON.stringify(field) + ', ' + v + ')');
      };
      scope.pickChallenge = function (id) { luaRefresh('challengeSelect("pick", ' + JSON.stringify(id) + '); busQuest.generateChallenge(false)'); };
      scope.generateChallenge = function (another) {
        luaRefresh((another ? '' : 'challengeSelect("any"); busQuest.') + 'generateChallenge(' + (another ? 'true' : 'false') + ')');
      };
      scope.startChallenge = function () { bngApi.engineLua('busQuest.startChallenge()'); };
      scope.newChallenge = function () { luaRefresh('newChallenge()'); scope.go('challenge'); };
      scope.continuePlaying = function () { luaRefresh('dismissSummary()'); scope.go('menu'); };
      scope.diff = function (n) { n = n || 0; return '●'.repeat(n) + '○'.repeat(Math.max(0, 5 - n)); };

      // ---- after a finished route / tour ----
      scope.newTour = function () { luaRefresh('newTourFromHere()'); scope.go('tour'); };
      scope.newScenic = function () { luaRefresh('dismissSummary()'); scope.ui.tourKind = 'scenic'; scope.go('tour'); };
      scope.scenicSel = function (id) { luaRefresh('scenicSelect(' + JSON.stringify(id) + ')'); };
      scope.startScenic = function (how) { bngApi.engineLua('busQuest.startScenic(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.gradeClass = function (l) { return { exc: l === 'Excellent', good: l === 'Good', avg: l === 'Average', poor: l === 'Poor' }; };
      scope.newRoute = function () { luaRefresh('dismissSummary()'); scope.go('city'); };
      // ---- BusQuest welcome menu ----
      scope.wq = { text: '', results: [], online: [], list: [], total: 0, hi: -1, opt: 'search', bus: true, done: false, available: 0, sent: null,
        onlineState: 'idle' };
      // ---- the worldwide search runs in Lua (bundled towns at once, then the BusQuest helper's online search) ----
      function foldName(x) { return (x || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/ø/g, 'o').replace(/æ/g, 'ae'); }
      function mergeLists() {
        var seen = {}, out = [];
        scope.wq.results.forEach(function (r) { seen[foldName(r.name) + '|' + foldName(r.country)] = true; out.push(r); });
        scope.wq.online.forEach(function (r) { var k = foldName(r.name) + '|' + foldName(r.country); if (!seen[k]) { seen[k] = true; out.push(r); } });
        scope.wq.list = out.slice(0, 12);
        if (scope.wq.hi >= scope.wq.list.length) scope.wq.hi = scope.wq.list.length ? 0 : -1;
        if (scope.wq.hi < 0 && scope.wq.list.length) scope.wq.hi = 0;
      }
      // real-world places can only be started on BeamNG.Earth; spawn points on their own map (Lua decides: r.playable / r.category)
      scope.playableHere = function (r) { return r && r.playable !== undefined ? !!r.playable : (r && (r.kind === 'spawn' || !!(scope.s.welcome && scope.s.welcome.onEarth))); };
      scope.catLabel = function (r) {
        var c = r && r.category;
        if (c === 'here') return '✓ this map';
        if (c === 'earth') return '✓ BeamNG.Earth';
        if (c === 'needsEarth') return 'needs BeamNG.Earth';
        return scope.playableHere(r) ? '✓ playable here' : 'needs BeamNG.Earth';
      };
      scope.where = function (r) { return r ? [r.region, r.country].filter(function (x) { return !!x; }).join(', ') : ''; };
      scope.kindIcon = function (k) { return { terminal: '🚏', town: '🏘️', place: '📌', challenge: '⛰️', spawn: '🅿️' }[k] || '📌'; };
      scope.movePhase = function (p) { return { start: 'Starting', loading: 'Loading', bus: 'Bringing your bus to', settle: 'Arriving at', done: 'Starting at' }[p] || 'Starting'; };
      scope.wqChange = function () {          // only when the text changes (no searching every frame)
        var t = scope.wq.text || '';
        scope.wq.hi = -1; scope.wq.done = false;
        if (!t.trim()) { scope.wq.results = []; scope.wq.online = []; scope.wq.list = []; scope.wq.total = 0; scope.wq.onlineState = 'idle'; return; }
        if (t === scope.wq.sent) return;
        scope.wq.sent = t;
        bngApi.engineLua('busQuest.welcomeSearch(' + JSON.stringify(t) + ')');
      };
      scope.wqPick = function (r) {
        if (!r) return;
        if (r.online) {
          bngApi.engineLua('busQuest.welcomeSelectOnline(' + [JSON.stringify(r.name), JSON.stringify(r.region || ''), JSON.stringify(r.country || ''),
            (+r.lat).toFixed(6), (+r.lon).toFixed(6), JSON.stringify(r.kind || 'town')].join(', ') + '); busQuest.requestState()');
        } else {
          bngApi.engineLua('busQuest.welcomeSelect(' + JSON.stringify(r.id) + '); busQuest.requestState()');
        }
        scope.wq.text = r.name; scope.wq.sent = r.name; scope.wq.results = []; scope.wq.online = []; scope.wq.list = [];
        scope.wq.hi = -1; scope.wq.done = false; scope.wq.onlineState = 'idle';
      };
      scope.wqKey = function (ev) {
        var n = scope.wq.list.length;
        if (ev.key === 'ArrowDown' || ev.keyCode === 40) { if (n) scope.wq.hi = (scope.wq.hi + 1) % n; ev.preventDefault(); }
        else if (ev.key === 'ArrowUp' || ev.keyCode === 38) { if (n) scope.wq.hi = (scope.wq.hi - 1 + n) % n; ev.preventDefault(); }
        else if (ev.key === 'Enter' || ev.keyCode === 13) { if (n) scope.wqPick(scope.wq.list[Math.max(0, scope.wq.hi)]); ev.preventDefault(); }
        else if (ev.key === 'Escape' || ev.keyCode === 27) { scope.wq.list = []; scope.wq.hi = -1; }
      };
      scope.wqStart = function () {
        var choice = scope.wq.opt === 'current' ? 'current' : 'selected';
        bngApi.engineLua('busQuest.welcomeStart(' + JSON.stringify(choice) + ', ' + (scope.wq.bus ? 'true' : 'false') + '); busQuest.requestState()');
      };
      scope.welcomeOpen = function () { luaRefresh('welcomeOpen()'); };
      scope.welcomeClose = function () { luaRefresh('welcomeClose()'); };
      scope.$on('BusQuestSearch', function (ev, data) {
        scope.$evalAsync(function () {
          if (!data || data.query !== scope.wq.text) return;   // an answer for older text: ignore
          scope.wq.results = arr(data.results); scope.wq.total = data.total || 0;
          scope.wq.online = arr(data.online); scope.wq.onlineState = data.onlineState || 'off';
          scope.wq.available = data.available || 0; scope.wq.done = scope.wq.onlineState !== 'loading'; mergeLists();
        });
      });

      // ---- saving / resume ----
      scope.modeName = function (m) { return m === 'tour' ? 'Bus Tour' : (m === 'challenge' ? 'Bus Challenge' : (m === 'scenic' ? 'Scenic Tour' : 'City Bus')); };
      scope.returnToNormal = function () { luaRefresh('returnToNormal()'); scope.go('menu'); scope.closePhone(); };
      scope.resume = function (how) { scope.ui.confirmDelete = false; luaRefresh('resumeTrip(' + JSON.stringify(how === 'drive' ? 'drive' : 'spawn') + ')'); };
      scope.deleteSaved = function () {
        if (!scope.ui.confirmDelete) { scope.ui.confirmDelete = true; return; }
        scope.ui.confirmDelete = false; luaRefresh('deleteSavedTrip()');
      };
      scope.normalDriving = function () { scope.returnToNormal(); };

      scope.routeName = function (id) {
        var r = (scope.s.routes || []).find(function (x) { return x.id === id; });
        return r ? 'Line ' + r.ref + ' → ' + r.destination : '';
      };
      scope.fmtDist = function (m) {
        if (m === undefined || m === null) return '';
        return m >= 1000 ? (m / 1000).toFixed(1) + ' km' : m + ' m';
      };
      scope.stars = function (r) {
        r = r || 0;
        var full = Math.floor(r), half = (r - full) >= 0.5;
        return '★'.repeat(full) + (half ? '½' : '') + '☆'.repeat(Math.max(0, 5 - full - (half ? 1 : 0)));
      };

      function arr(x) { return Array.isArray(x) ? x : (x ? Object.values(x) : []); }

      scope.$on('BusQuestState', function (ev, data) {
        scope.$evalAsync(function () {
          if (!data) return;
          data.routes = arr(data.routes);
          if (data.scenic) data.scenic.list = arr(data.scenic.list);
          if (data.location) {
            data.location.cities = arr(data.location.cities);
            if (scope.lastLocVersion !== undefined && data.location.version !== scope.lastLocVersion) {
              scope.ui.showRemoteCity = false; scope.ui.showRemoteTour = false;   // new place: show what is here
              if (scope.ui.tourKind === 'regular' && data.location.isEarth && !data.location.tourInside) scope.ui.tourKind = null;
            }
            scope.lastLocVersion = data.location.version;
          }
          if (data.achievements) data.achievements.list = arr(data.achievements.list);
          if (data.summary && data.summary.skill) {
            ['good', 'bad', 'notes'].forEach(function (k) { data.summary.skill[k] = arr(data.summary.skill[k]); });
            data.summary.skill.scores = data.summary.skill.scores || {};
          }
          if (data.tourBus) { data.tourBus.list = arr(data.tourBus.list); data.tourBus.list.forEach(function (b) { b.configs = arr(b.configs); b.modes = arr(b.modes); }); }
          if (data.profile) { data.profile.cats = arr(data.profile.cats); data.profile.recent = arr(data.profile.recent); }
          if (data.career) { data.career.unlocks = arr(data.career.unlocks); data.career.satisfaction = arr(data.career.satisfaction); }
          if (data.summary && data.summary.skill && data.summary.skill.career) {
            var cr = data.summary.skill.career;
            ['xpLines', 'repLines', 'messages', 'unlocked'].forEach(function (k) { cr[k] = arr(cr[k]); });
          }
          if (data.summary && data.summary.abandon) data.summary.abandon.crashes = arr(data.summary.abandon.crashes);
          if (data.summary && data.summary.report) {
            data.summary.report.penalties = arr(data.summary.report.penalties);
            data.summary.report.achievements = arr(data.summary.report.achievements);
          }
          if (data.job) {
            data.job.stops = arr(data.job.stops);
            data.job.seats = arr(data.job.seats);
            if (data.job.boarding) data.job.boarding.queue = arr(data.job.boarding.queue);
          }
          if (data.controls && data.controls.steps) {
            Object.keys(data.controls.steps).forEach(function (k) {
              data.controls.steps[k].titles = arr(data.controls.steps[k].titles);
              data.controls.steps[k].ids = arr(data.controls.steps[k].ids);
              data.controls.steps[k].items = arr(data.controls.steps[k].items);
            });
            data.controls.actions = arr(data.controls.actions);
          }
          if (data.challenge) {
            data.challenge.list = arr(data.challenge.list);
            data.challenge.types = arr(data.challenge.types);
            data.challenge.list.forEach(function (c) { c.types = arr(c.types); c.typeNames = arr(c.typeNames); });
            if (data.challenge.result) {
              data.challenge.result.notes = arr(data.challenge.result.notes);
              if (data.challenge.result.plan) {
                data.challenge.result.plan.reasons = arr(data.challenge.result.plan.reasons);
                data.challenge.result.plan.types = arr(data.challenge.result.plan.types);
              }
            }
          }
          if (data.tour) {
            ['towns', 'destinations', 'dirList'].forEach(function (k) { data.tour[k] = arr(data.tour[k]); });
            if (data.tour.result) {
              data.tour.result.notes = arr(data.tour.result.notes);
              data.tour.result.alternatives = arr(data.tour.result.alternatives);
              if (data.tour.result.plan) data.tour.result.plan.stopNames = arr(data.tour.result.plan.stopNames);
            }
          }
          if (data.cityBus) {
            data.cityBus.cities = arr(data.cityBus.cities);
            data.cityBus.routes = arr(data.cityBus.routes);
            data.cityBus.nearby = data.cityBus.nearby || {};
          }
          if (data.tour && data.tour.regional && data.tour.regional.preview) data.tour.regional.preview.stopNames = arr(data.tour.regional.preview.stopNames);
          if (data.sights && data.sights.preview) data.sights.preview.sightNames = arr(data.sights.preview.sightNames);
          data.sights = data.sights || {}; data.helper = data.helper || { state: 'off' };
          data.scenicHere = data.scenicHere || {}; data.scenicHere.routes = arr(data.scenicHere.routes);
          data.scenicHere.routes.forEach(function (r) { r.sightNames = arr(r.sightNames); });
          if (data.distance) {
            data.distance.categories = arr(data.distance.categories);
            ['city', 'tour', 'challenge'].forEach(function (m) {   // don't overwrite the box while typing
              if (data.distance[m] && !scope.km['edit_' + m]) scope.km[m] = String(data.distance[m].km);
            });
          }
          // keep checkbox edits from being overwritten mid-click
          scope.s = data;
          // Scenic tab open in a new place: find its scenic routes once (per place)
          if (scope.ui.screen === 'tour' && scope.tk() === 'scenic' && data.location && data.location.isEarth && data.location.lat != null
              && !data.location.tourInside && !data.scenicHere.loaded && !data.scenicHere.loading && scope.ui.scenicAutoAt !== data.location.version) {
            scope.ui.scenicAutoAt = data.location.version;
            luaRefresh('loadScenicHere(false)');
          }
        });
      });

      bngApi.engineLua('extensions.load("busQuest")');
      bngApi.engineLua('busQuest.requestState()');
    }
  };
}]);
