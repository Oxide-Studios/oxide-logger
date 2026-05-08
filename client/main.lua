for name, fn in pairs(Logger) do
    if type(fn) == 'function' then exports(name, fn) end
end
