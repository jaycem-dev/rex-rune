-- Local reproduction only. Do not include this file in the PR changes.

rex.action({
  name = "repro_picker_focus",
  title = "Repro picker focus",
  run = function(ctx)
    local home = assert(os.getenv("HOME"))
    local found = rex.exec({
      "find", "-L", home, "-mindepth", "1", "-maxdepth", "1",
      "-type", "d", "!", "-name", ".*", "-printf", "%f\\0",
    }, { timeout = 5 })
    assert(found and found.ok, "Could not list home directories")

    local items = {}
    for name in found.stdout:gmatch("([^%z]+)%z") do
      items[#items + 1] = { id = name, title = name }
    end
    assert(#items > 0, "No visible subdirectories in HOME")
    table.sort(items, function(a, b) return a.title < b.title end)

    local listed, list_err = rex.call("session.list")
    if not listed then error(list_err, 0) end
    local sessions, has_origin = {}, false
    for _, session in ipairs(listed.sessions or {}) do
      if session.label then sessions[session.label] = session.session_id end
      if session.session_id == ctx.session_id then has_origin = true end
    end

    local name, why, detail = rex.ui.pick({ title = "Home directory", items = items })
    if not name then
      if why == "cancelled" or why == "timeout" then return end
      error(detail or why or "pick failed", 0)
    end

    local session_id = sessions[name]
    if not session_id then
      local created, err = rex.call("session.create", {
        label = name,
        initial_windows = {
          {
            window_label = "terminal",
            layout = rex.layout.block({
              flavor = "com.superlogical.terminal.shell",
              label = name,
              options = { cwd = home .. "/" .. name },
            }),
          },
        },
      })
      if not created then error(err, 0) end
      session_id = created.session_id
    end

    local args = { session_id = session_id }
    if has_origin and (ctx.origin == "key" or ctx.origin == "palette") then
      rex.client.queue("session.select", args)
      return
    end

    local apps, err = rex.call("client.list", { kinds = { "app" } })
    if not apps then error(err, 0) end
    for _, client in ipairs(apps.clients or {}) do
      if client.connection_state == "connected" then
        local result, refusal = rex.call("client.perform", {
          client_id = client.client_id,
          session_id = session_id,
          action = "session.select",
          args = args,
          origin = ctx.origin,
        })
        if refusal then error(refusal, 0) end
        return result
      end
    end
    error("Connect Rune first", 0)
  end,
})

rex.bind("ctrl+shift+k", "repro_picker_focus")
