// BusQuest Ticket Machine: the driver's panel for the optional Realistic ticket system.
// It only shows what BusQuest's Lua sends ('BusQuestTickets') and sends button presses back. Lua decides
// everything: who is waiting, which stops are valid, whether a ticket can be issued (busQuest.lua › ticket machine).
angular.module('beamng.apps')
.directive('busQuestTickets', ['$injector', function ($injector) {
  return {
    template: `
<div class="bqt-wrap">
 <link type="text/css" rel="stylesheet" href="/ui/modules/apps/BusQuestTickets/app.css">
 <div class="bqt-head">
  <span class="bqt-brand">BUSQUEST <b>TICKETS</b></span>
  <span class="bqt-count" ng-if="t.active">{{t.onboard}}/{{t.capacity}} on board</span>
 </div>

 <div class="bqt-body">
  <div class="bqt-info" ng-if="!t.enabled && !t.active">
   Realistic tickets are off.<br><small>Turn them on in BusQuest Phone › Settings › Passenger system. You can move and resize this app like any BeamNG app.</small>
  </div>
  <div class="bqt-info" ng-if="t.enabled && !t.inJob">
   Ready.<br><small>Start a City Bus or Bus Tour job. At each stop, open the doors: passengers come to you one at a time.</small>
  </div>
  <div class="bqt-info" ng-if="t.note">{{t.note}}</div>

  <div ng-if="t.active">
   <div class="bqt-line">
    <span class="bqt-ref" ng-style="{background: t.line.color || '#f07a1a'}" ng-if="t.line.ref">{{t.line.ref}}</span>
    <span class="bqt-dir">{{t.line.from}} → {{t.line.to}}</span>
   </div>

   <div class="bqt-last" ng-if="t.last && !t.request" ng-class="t.last.result">
    <span ng-if="t.last.result=='issued'">✓ Ticket issued · #{{t.last.num}} to {{t.last.dest}}</span>
    <span ng-if="t.last.result=='wrong'">! Ticket to {{t.last.dest}} · #{{t.last.num}} asked for {{t.last.requested}}</span>
    <span ng-if="t.last.result=='rejected'">✕ #{{t.last.num}} rejected</span>
   </div>

   <!-- a passenger is asking for a ticket -->
   <div class="bqt-card" ng-if="t.request">
    <div class="bqt-label">New passenger</div>
    <div class="bqt-pax">{{t.request.icon}} Passenger #{{t.request.num}} <small>{{t.request.typeName}}</small></div>
    <div class="bqt-label">Requested destination</div>
    <div class="bqt-req">{{t.request.requestedName}}</div>
    <div class="bqt-label">Select destination</div>
    <div class="bqt-list">
     <div class="bqt-opt" ng-repeat="o in t.request.options" ng-class="{sel: o.idx == t.request.selected, req: o.requested}" ng-click="select(o.idx)">
      <span>{{o.name}}</span><small ng-if="o.requested">requested</small><small ng-if="!o.requested">{{o.n}} stop{{o.n == 1 ? '' : 's'}}</small>
     </div>
     <div class="bqt-more" ng-if="t.request.more">+ {{t.request.more}} stops further on</div>
    </div>
    <div class="bqt-fare">Fare <b>{{t.request.fare}} kr</b></div>
    <div class="bqt-btns">
     <button class="bqt-btn issue" ng-disabled="busy" ng-click="issue()">ISSUE TICKET</button>
     <button class="bqt-btn reject" ng-disabled="busy" ng-click="reject()">REJECT</button>
    </div>
    <div class="bqt-small" ng-if="t.waiting">{{t.waiting}} more waiting</div>
   </div>

   <!-- at the stop, nobody asking right now -->
   <div class="bqt-card quiet" ng-if="!t.request && t.atStop">
    <div ng-if="t.alighting">⬇ Passengers getting off at {{t.stop}} ({{t.alighting}})</div>
    <div ng-if="!t.alighting && t.walking">{{t.walking.icon}} #{{t.walking.num}} boarding · ticket to {{t.walking.dest}}</div>
    <div ng-if="!t.alighting && !t.walking && t.waiting">Next passenger coming…</div>
    <div ng-if="!t.alighting && !t.walking && !t.waiting">Everyone is served. Close the doors.</div>
   </div>

   <div class="bqt-card quiet" ng-if="!t.atStop">
    <div class="bqt-label">Next stop</div>
    <div class="bqt-next">{{t.nextStop}}</div>
    <div class="bqt-small">Stop and open the doors to serve passengers.</div>
   </div>

   <div class="bqt-totals" ng-if="t.totals">Issued {{t.totals.issued}} · Rejected {{t.totals.rejected}}<span ng-if="t.totals.wrong"> · Other stop {{t.totals.wrong}}</span></div>
  </div>
 </div>
</div>`,
    replace: true,
    restrict: 'EA',
    link: function (scope) {
      scope.t = {};
      scope.busy = false;
      function arr(x) { return Array.isArray(x) ? x : (x ? Object.values(x) : []); }
      function q(v) { return JSON.stringify(String(v)); }
      function call(fn, args) {
        if (!scope.t.request) return;
        scope.busy = true; // until BusQuest answers with the next state (no double tickets from double clicks)
        bngApi.engineLua('busQuest.' + fn + '(' + args.join(', ') + ')');
      }
      scope.select = function (idx) {
        if (!scope.t.request || scope.busy) return;
        scope.t.request.selected = idx; // shown at once; BusQuest checks and keeps it
        bngApi.engineLua('busQuest.ticketSelect(' + q(scope.t.token) + ', ' + Number(scope.t.request.id) + ', ' + Number(idx) + ')');
      };
      scope.issue = function () {
        var r = scope.t.request;
        if (r) call('ticketIssue', [q(scope.t.token), Number(r.id), Number(r.selected)]);
      };
      scope.reject = function () {
        var r = scope.t.request;
        if (r) call('ticketReject', [q(scope.t.token), Number(r.id)]);
      };
      scope.$on('BusQuestTickets', function (ev, data) {
        scope.$evalAsync(function () {
          if (!data) return;
          if (data.request) data.request.options = arr(data.request.options);
          scope.busy = false; // BusQuest has answered (it refuses a second press for the same passenger itself)
          scope.t = data;
        });
      });
      // (re)loaded: ask BusQuest for the current state (nothing is kept in the page)
      bngApi.engineLua('if busQuest and busQuest.ticketState then busQuest.ticketState() end');
    }
  };
}]);
