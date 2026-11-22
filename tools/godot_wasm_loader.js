// Cloudflare Pages rejects uploaded files larger than 25 MiB. Godot's
// single-threaded web engine is larger than that, so the export ships
// index.wasm.gz and this script turns a fetch of index.wasm into the
// decompressed bytes the engine expects.
//
// Fetch already undoes Content-Encoding, so the payload may arrive as gzip
// or as raw wasm. Both are accepted.
(function () {
	var originalFetch = window.fetch.bind(window);

	function gzipUrl(input) {
		var raw = typeof input === "string" ? input : input && input.url;
		if (!raw) {
			return null;
		}
		var absolute = new URL(raw, window.location.href);
		if (!absolute.pathname.endsWith("/index.wasm")) {
			return null;
		}
		absolute.pathname += ".gz";
		return absolute.href;
	}

	function isGzip(bytes) {
		return bytes.length >= 2 && bytes[0] === 0x1f && bytes[1] === 0x8b;
	}

	function isWasm(bytes) {
		return bytes.length >= 4 && bytes[0] === 0x00 && bytes[1] === 0x61 && bytes[2] === 0x73 && bytes[3] === 0x6d;
	}

	window.fetch = function (input, init) {
		var gzUrl = gzipUrl(input);
		if (!gzUrl) {
			return originalFetch(input, init);
		}
		return originalFetch(gzUrl, init).then(function (response) {
			if (!response.ok) {
				throw new Error("Failed to download " + gzUrl + " (" + response.status + ")");
			}
			return response.arrayBuffer().then(function (buffer) {
				var bytes = new Uint8Array(buffer);
				if (isGzip(bytes)) {
					if (typeof DecompressionStream !== "function") {
						throw new Error("This browser cannot decompress the game.");
					}
					var stream = new Blob([buffer]).stream().pipeThrough(new DecompressionStream("gzip"));
					return new Response(stream).arrayBuffer();
				}
				if (!isWasm(bytes)) {
					throw new Error("Downloaded engine file is neither gzip nor WebAssembly.");
				}
				return buffer;
			}).then(function (wasmBuffer) {
				return new Response(wasmBuffer, {
					status: 200,
					headers: { "Content-Type": "application/wasm" },
				});
			});
		});
	};
})();
