// A tiny stand-in for PostHog's browser library, so browser tests never touch
// the network. It only records how it was called, in order, in window.__calls.
window.__calls = [];
window.__captures = [];
window.__identified = [];
window.__registered = [];
window.posthog = {
  init: function (key, options) {
    window.__calls.push('init');
    window.__initCalls = (window.__initCalls || 0) + 1;
    window.__initArgs = [key, options];
    // posthog-js keeps the project token in its config once it is initialised.
    window.posthog.config = Object.assign({}, options, { token: key });
  },
  opt_out_capturing: function () {
    window.__calls.push('opt_out_capturing');
    window.__optedOut = true;
  },
  has_opted_out_capturing: function () { return window.__optedOut === true; },
  opt_in_capturing: function (options) {
    window.__calls.push('opt_in_capturing');
    window.__optedOut = false;
    window.__optInOptions = (window.__optInOptions || []).concat([options]);
  },
  capture: function (event, props) {
    window.__calls.push('capture');
    window.__captures.push([event, props]);
  },
  identify: function (id) {
    window.__calls.push('identify');
    window.__identified.push(id);
  },
  register: function (props) {
    window.__calls.push('register');
    window.__registered.push(props);
  },
  // As the real library does, reset() forgets an opt-out along with the user.
  reset: function () {
    window.__calls.push('reset');
    window.__optedOut = false;
  },
  // What the heatmap bridge replaces and calls.
  scrollManager: { scrollY: function () { return 0; }, scrollX: function () { return 7; } },
  loadToolbar: function (state) {
    window.__calls.push('loadToolbar');
    window.__toolbarState = state;
    return true;
  },
};
