{{flutter_js}}
{{flutter_build_config}}

(function () {
  if (typeof window.ironVibeShowBoot === 'function') {
    window.ironVibeShowBoot('App 0%');
  }

  var bootFailed = false;

  function ironVibeShow(text) {
    if (typeof window.ironVibeShowBoot === 'function') {
      window.ironVibeShowBoot(text);
    }
  }

  function ironVibeUrl(path) {
    return new URL(path, document.baseURI).toString();
  }

  function ironVibeProgress(label, received, total) {
    var mb = (received / (1024 * 1024)).toFixed(1);
    if (total > 0 && received <= total) {
      var pct = Math.floor((received * 100) / total);
      return label + ' ' + pct + '% · ' + mb + ' MB';
    }
    return label + ' ' + mb + ' MB';
  }

  function ironVibeDownload(url, label, minBytes) {
    return fetch(url, { cache: 'reload' }).then(function (res) {
      if (!res.ok || !res.body || !res.body.getReader) {
        throw new Error(label + ' download failed (' + res.status + ')');
      }
      var total = Number(res.headers.get('Content-Length')) || 0;
      var reader = res.body.getReader();
      var chunks = [];
      var received = 0;
      function pump() {
        return reader.read().then(function (step) {
          if (step.done) {
            if (received < minBytes) {
              throw new Error(
                label + ' stopped at ' + (received / (1024 * 1024)).toFixed(1) + ' MB',
              );
            }
            var out = new Uint8Array(received);
            var offset = 0;
            for (var i = 0; i < chunks.length; i++) {
              out.set(chunks[i], offset);
              offset += chunks[i].length;
            }
            ironVibeShow(label + ' 100%');
            return out.buffer;
          }
          chunks.push(step.value);
          received += step.value.length;
          ironVibeShow(ironVibeProgress(label, received, total));
          return pump();
        });
      }
      return pump();
    });
  }

  function ironVibeUseDownloadedScript(blobUrl) {
    function retarget(node) {
      if (!node || node.tagName !== 'SCRIPT') return;
      if (typeof node.src === 'string' && node.src.indexOf('main.dart.js') !== -1) {
        node.src = blobUrl;
      }
    }
    var append = Element.prototype.append;
    Element.prototype.append = function () {
      for (var i = 0; i < arguments.length; i++) retarget(arguments[i]);
      return append.apply(this, arguments);
    };
    var appendChild = Element.prototype.appendChild;
    Element.prototype.appendChild = function (node) {
      retarget(node);
      return appendChild.call(this, node);
    };
  }

  function ironVibeForceCpuCanvasKit() {
    try {
      var platform = '';
      if (window.Telegram && Telegram.WebApp && Telegram.WebApp.platform) {
        platform = String(Telegram.WebApp.platform).toLowerCase();
      }
      if (platform === 'android') return true;
      if (platform === 'ios' ||
          platform === 'macos' ||
          platform === 'tdesktop' ||
          platform === 'unigram' ||
          platform === 'weba' ||
          platform === 'webk') {
        return false;
      }
    } catch (e) {}
    return /Android/i.test(navigator.userAgent || '');
  }

  var kitConfig = {
    // Android Telegram WebView often has no usable GPU. iPhone pays ~500ms
    // tap latency if we force the CPU rasterizer there too.
    canvasKitForceCpuOnly: ironVibeForceCpuCanvasKit(),
    // The Chromium-lite build hangs in Telegram's WebView even when the
    // browser advertises ImageDecoder. The full local build starts.
    canvasKitVariant: 'full',
    useLocalCanvasKit: true,
    canvasKitBaseUrl: '/ironvibe-tg/canvaskit/',
  };

  var wasmUrl = ironVibeUrl('canvaskit/canvaskit.wasm');
  ironVibeDownload(ironVibeUrl('main.dart.js'), 'App', 1000000)
    .then(function (appBuf) {
      var blobUrl = URL.createObjectURL(
        new Blob([appBuf], { type: 'text/javascript' }),
      );
      ironVibeUseDownloadedScript(blobUrl);
      return ironVibeDownload(wasmUrl, 'Engine', 1000000);
    })
    .then(function (wasmBuf) {
      window.ironVibeWasmBytes = wasmBuf;
      var originalFetch = window.fetch.bind(window);
      window.fetch = function (input, init) {
        var url = typeof input === 'string' ? input : (input && input.url) || '';
        if (url.indexOf('canvaskit.wasm') !== -1 && window.ironVibeWasmBytes) {
          return Promise.resolve(
            new Response(window.ironVibeWasmBytes.slice(0), {
              status: 200,
              headers: { 'Content-Type': 'application/wasm' },
            }),
          );
        }
        return originalFetch(input, init);
      };
      ironVibeShow('Starting');
      _flutter.loader.load({
        config: kitConfig,
        onEntrypointLoaded: async function (engineInitializer) {
          ironVibeShow('Starting');
          try {
            const appRunner = await engineInitializer.initializeEngine(kitConfig);
            ironVibeShow('Opening');
            await appRunner.runApp();
          } catch (err) {
            bootFailed = true;
            ironVibeShow('Error: ' + (err && err.message ? err.message : String(err)));
            throw err;
          }
        },
      });
    })
    .catch(function (err) {
      bootFailed = true;
      ironVibeShow('Error: ' + (err && err.message ? err.message : String(err)));
    });
})();
