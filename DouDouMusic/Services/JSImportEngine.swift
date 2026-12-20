import Foundation
import JavaScriptCore

enum ImportSourcePaths {
    static var scriptURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base
            .appendingPathComponent("DouDouMusic", isDirectory: true)
            .appendingPathComponent("music-source.js")
    }
}

private final class JSHTTPBox {
    var data: Data?
    var error: Error?
}

/// 导入的 .js 音源解析引擎：在后台线程用 JavaScriptCore 执行脚本
/// 支持两种脚本：
/// 1) 简单接口：function resolve(song) 返回原版音频 URL（或 {url: "..."}）
/// 2) LX Music 风格：lx.on('request', ({source, action, info}) => ...) 返回 Promise<string> 或 string
final class JSImportEngine {
    static let shared = JSImportEngine()

    private let queue = DispatchQueue(label: "com.doudou.music.jsimport", qos: .userInitiated)
    private init() {}

    func resolve(song: Song) async -> URL? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let script = try? String(contentsOf: ImportSourcePaths.scriptURL, encoding: .utf8),
                      !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Self.evaluate(script: script, song: song))
            }
        }
    }

    private static func evaluate(script: String, song: Song) -> URL? {
        guard let context = JSContext() else { return nil }
        let httpBlock: @convention(block) (String, String, String, String) -> String = { method, urlString, headersJSON, body in
            performRequest(method: method, urlString: urlString, headersJSON: headersJSON, body: body)
        }
        context.setObject(unsafeBitCast(httpBlock, to: AnyObject.self), forKeyedSubscript: "__nativeHttp" as NSString)
        context.evaluateScript(prelude)
        context.evaluateScript(script)

        let songDict: [String: Any] = [
            "id": song.id,
            "source": song.source.rawValue,
            "sourceId": song.sourceId,
            "title": song.title,
            "artist": song.artist,
            "album": song.album,
            "duration": song.duration,
            "fee": song.fee,
            "isVIP": song.isVIP,
        ]
        guard let call = context.objectForKeyedSubscript("__doudouCall"),
              let songValue = JSValue(object: songDict, in: context) else { return nil }
        call.call(withArguments: [songValue])

        guard let result = context.objectForKeyedSubscript("__doudouResult"),
              !result.isNull, !result.isUndefined else { return nil }
        var raw: String?
        if result.isString, let value = result.toString() {
            raw = value
        } else if let urlValue = result.forProperty("url"), urlValue.isString {
            raw = urlValue.toString()
        }
        guard let urlString = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !urlString.isEmpty else { return nil }
        return HTTPClient.normalizeURL(urlString)
    }

    private static func performRequest(method: String, urlString: String, headersJSON: String, body: String) -> String {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return "" }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        if let data = headersJSON.data(using: .utf8),
           let headers = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for (key, value) in headers {
                if let string = value as? String {
                    request.setValue(string, forHTTPHeaderField: key)
                }
            }
        }
        if method == "POST" {
            request.httpBody = body.data(using: .utf8)
        }
        let box = JSHTTPBox()
        let semaphore = DispatchSemaphore(value: 0)
        let task = URLSession.shared.dataTask(with: request) { data, _, error in
            box.data = data
            box.error = error
            semaphore.signal()
        }
        task.resume()
        _ = semaphore.wait(timeout: .now() + 20)
        if let data = box.data {
            return String(data: data, encoding: .utf8) ?? ""
        }
        return ""
    }

    private static let prelude = """
    globalThis.console = { log(){}, warn(){}, error(){}, info(){}, debug(){} };
    const __httpFetch = (method, url, headers, body) => {
      try {
        const h = headers && typeof headers === 'object' ? JSON.stringify(headers) : (typeof headers === 'string' ? headers : '{}');
        return __nativeHttp(String(method || 'GET').toUpperCase(), String(url), h, body == null ? '' : String(body));
      } catch (e) { return ''; }
    };
    globalThis.httpGet = (url, headers) => __httpFetch('GET', url, headers || {}, '');
    globalThis.httpPost = (url, body, headers) => __httpFetch('POST', url, headers || {}, body == null ? '' : body);
    globalThis.httpRequest = (method, url, headers, body) => __httpFetch(method, url, headers, body);
    const __lxHandlers = {};
    globalThis.__lxHandlers = __lxHandlers;
    globalThis.lx = {
      EVENT_NAMES: { request: 'request', inited: 'inited', updateInfo: 'updateInfo' },
      version: '2.0.0',
      env: 'mobile',
      currentScriptInfo: { name: 'doudou-import', description: 'imported by DouDouMusic' },
      on(name, fn) { __lxHandlers[name] = fn; },
      send(name, data) { if (name === 'inited') globalThis.__lxInited = data; },
      request(url, options, callback) {
        const opts = options || {};
        const method = String(opts.method || 'GET').toUpperCase();
        let body = '';
        if (opts.body != null) body = typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body);
        const raw = __httpFetch(method, url, opts.headers || {}, body);
        const resp = { statusCode: 200, headers: {}, body: raw };
        if (typeof callback === 'function') callback(null, resp, raw);
      }
    };
    globalThis.__doudouCall = function(song) {
      globalThis.__doudouResult = null;
      globalThis.__doudouError = null;
      try {
        if (typeof globalThis.resolve === 'function') {
          const r = globalThis.resolve(song);
          if (r && typeof r.then === 'function') {
            r.then(v => globalThis.__doudouResult = v).catch(e => globalThis.__doudouError = String(e));
          } else {
            globalThis.__doudouResult = r;
          }
          return;
        }
        if (typeof globalThis.__lxHandlers.request === 'function') {
          const source = song.source === 'netease' ? 'wy' : (song.source === 'kuwo' ? 'kw' : song.source);
          const musicInfo = {
            songmid: song.sourceId, id: song.sourceId, songId: song.sourceId,
            hash: song.sourceId, copyrightId: song.sourceId,
            name: song.title, singer: song.artist,
            albumName: song.album, album: song.album,
            interval: Math.round(song.duration), duration: Math.round(song.duration * 1000),
            fee: song.fee, source: source
          };
          const r = globalThis.__lxHandlers.request({
            source: source,
            action: 'musicUrl',
            info: { type: 'music', musicInfo: musicInfo }
          });
          if (r && typeof r.then === 'function') {
            r.then(v => globalThis.__doudouResult = v).catch(e => globalThis.__doudouError = String(e));
          } else {
            globalThis.__doudouResult = r;
          }
          return;
        }
        globalThis.__doudouError = '脚本缺少 resolve(song) 函数';
      } catch (e) {
        globalThis.__doudouError = String(e && e.message ? e.message : e);
      }
    };
    """
}
