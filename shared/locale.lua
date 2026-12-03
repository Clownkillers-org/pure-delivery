Locales = Locales or {}

function L(key, ...)
    local set = Locales[Config.Locale] or Locales.en or {}
    local s = set[key] or (Locales.en and Locales.en[key]) or key
    if select('#', ...) > 0 then
        local ok, out = pcall(string.format, s, ...)
        if ok then return out end
    end
    return s
end
