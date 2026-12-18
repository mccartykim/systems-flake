/**
 * Pair a browser through the reverse proxy.
 *
 * Authelia authenticates the person at the edge and Caddy forwards the
 * resulting Remote-User header. This route trades that header for the current
 * process launch token, so a browser that already passed Authelia obtains
 * DSH's own session cookie without anyone copying a token URL out of the
 * journal.
 *
 * The token exchange stays DSH's job: the route only redirects to
 * ctx.connection.authenticatedUrl(), the same URL dsh prints at startup. This
 * is not a second identity system, and it adds no user database.
 *
 * The listener stays reachable on historian's Nebula address for break-glass
 * use, where the token is still required. That is why the route accepts only
 * the declared proxy peer: any other peer could send Remote-User itself and
 * turn /pair into a tokenless bypass. The check names the reverse proxy, not
 * the browser's network; the browser can be on LTE, a LAN, or the overlay.
 */

/** The Web carrier and the two services the redirect needs. */
export const inject = ['webServer', 'connection', 'webApp']

/**
 * @param {import('@deepseek-ai/cordis').Context} ctx
 * @param {{ trustedProxies?: string[] } | undefined} config
 */
export function apply(ctx, config) {
  const trustedProxies = new Set(config?.trustedProxies ?? [])
  if (trustedProxies.size === 0) {
    throw new Error('dsh-pair: trustedProxies must name the reverse proxy peer')
  }

  ctx.effect(() => ctx.webServer.register({
    kind: 'exact',
    path: '/pair',
    handler(req, res) {
      if (req.method !== 'GET') {
        res.writeHead(405, {'allow': 'GET', 'cache-control': 'no-store'})
        res.end()
        return
      }

      // Caddy dials the service from its own address, not the browser's.
      // IPv4 on a dual-stack listener arrives as ::ffff:a.b.c.d.
      const peer = req.socket.remoteAddress?.replace(/^::ffff:/u, '')
      const user = req.headers['remote-user']
      if (peer === undefined || !trustedProxies.has(peer) || typeof user !== 'string' || user.length === 0) {
        res.writeHead(403, {
          'cache-control': 'no-store',
          'content-type': 'text/plain; charset=utf-8',
        })
        res.end('pairing is available only through the reverse proxy\n')
        return
      }

      // 303 keeps the browser on GET. The token is in the URL for one hop,
      // then dsh's own 303 drops it and sets the cookie.
      res.writeHead(303, {
        'cache-control': 'no-store',
        'location': ctx.connection.authenticatedUrl(ctx.webApp.getAdvertisedUrl()),
        'referrer-policy': 'no-referrer',
      })
      res.end()
    },
  }), 'dsh-pair: /pair route')
}
