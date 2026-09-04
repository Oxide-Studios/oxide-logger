-- `/oxide:diag` moved to o-link. Support tooling belongs with the hard dependency
-- every product already ships, so a customer can always produce a snapshot without
-- installing this optional resource. What remains here is the enrichment o-link
-- cannot provide on its own: the captured-error ring buffer.
--
-- o-link reads this through the `logger` namespace adapter, gated on this
-- resource being started, so it stays optional at both ends.

exports('GetRecentErrors', function(limit)
    return ErrorCapture.GetRecent(limit or 50)
end)
