// BusQuest Messages: BusQuest's messages ("Stopped at …", "Doors closed …", level-ups …) as styled cards.
// While this app is on screen it tells BusQuest so every few seconds; BusQuest then sends its messages here
// (event 'BusQuestToast') instead of BeamNG's normal message. Remove the app and the normal messages come back.
angular.module('beamng.apps')
.directive('busQuestMessages', ['$interval', '$timeout', function ($interval, $timeout) {
  return {
    template: `
<div class="bqm-wrap">
 <link type="text/css" rel="stylesheet" href="/ui/modules/apps/BusQuestMessages/app.css">
 <div class="bqm-toast" ng-repeat="t in toasts track by t.id" ng-class="[t.kind, t.leaving ? 'leaving' : '']" ng-click="close(t)">
  <div class="bqm-icon">{{icons[t.kind] || icons.info}}</div>
  <div class="bqm-main">
   <div class="bqm-tag">BUSQUEST <span>{{labels[t.kind] || labels.info}}</span></div>
   <div class="bqm-text">{{t.text}}</div>
  </div>
  <div class="bqm-time" ng-style="{'animation-duration': t.secs + 's'}"></div>
 </div>
 <div class="bqm-preview" ng-if="!toasts.length && preview">BusQuest messages appear here</div>
</div>`,
    replace: true,
    restrict: 'EA',
    link: function (scope) {
      var MAX = 3;
      scope.toasts = [];
      scope.preview = true; // a hint until the first message, so the app can be placed
      scope.icons = { info: 'i', good: '✓', warn: '!', stop: '🚏', route: '➜' };
      scope.labels = { info: 'INFO', good: 'NICE', warn: 'NOTE', stop: 'STOP', route: 'ROUTE' };
      function remove(t) {
        if (t.leaving) return;
        t.leaving = true;
        $timeout(function () { scope.toasts = scope.toasts.filter(function (x) { return x !== t; }); }, 260);
      }
      scope.close = remove;
      scope.$on('BusQuestToast', function (ev, data) {
        scope.$evalAsync(function () {
          if (!data || !data.text) return;
          scope.preview = false;
          // the same text again while it is still shown: show it once (fresh timer)
          scope.toasts.filter(function (x) { return x.text === data.text; }).forEach(function (x) { remove(x); });
          var t = { id: data.id, text: String(data.text), kind: data.kind || 'info', secs: Math.max(2, Number(data.secs) || 5) };
          scope.toasts.unshift(t);
          scope.toasts.slice(MAX).forEach(remove);
          $timeout(function () { remove(t); }, t.secs * 1000);
        });
      });
      function alive() { bngApi.engineLua('if busQuest and busQuest.toastAlive then busQuest.toastAlive() end'); }
      alive();
      var timer = $interval(alive, 2500);
      scope.$on('$destroy', function () { $interval.cancel(timer); });
    }
  };
}]);
