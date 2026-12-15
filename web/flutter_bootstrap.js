{{flutter_js}}
{{flutter_build_config}}

// Use the graphics engine bundled with the app instead of Google's copy, so
// the Content-Security-Policy in index.html can refuse scripts from elsewhere.
_flutter.loader.load({
  config: { canvasKitBaseUrl: "canvaskit/" },
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}},
  },
});
