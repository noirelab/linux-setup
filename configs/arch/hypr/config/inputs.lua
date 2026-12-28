-- Input configuration

hl.config({
    input = {
        kb_layout = "br",
        kb_model = "abnt2",
        -- sensitivity = -0.25,
        accel_profile = "flat",
    },
    -- Uncomment the section below to enable software cursors; this can help with cursor display or behavior issues
    -- cursor = {
    --     no_hardware_cursors = 1,
    -- },
})

-- Teclados físicos ANSI (sem a tecla extra do ABNT2): layout em ~/.config/xkb/symbols/bransi
for _, name in ipairs({
    "semico-usb-keyboard",
    -- AULA F99 Pro pelo receptor 2.4G
    "compx-2.4g-wireless-receiver",
    "compx-2.4g-wireless-receiver-keyboard",
    -- AULA F99 Pro pelo cabo
    "by-tech-gaming-keyboard",
    "by-tech-gaming-keyboard-1",
}) do
    hl.device({
        name = name,
        kb_layout = "bransi",
    })
end

-- Scroll do knob (bindKnob em binds.lua) sai pelo ydotool, que só manda degrau inteiro: encurtar o passo aqui.
-- Vale também para o `cu scroll`. Menor = mais suave. O sufixo -1 muda conforme a ordem de criação
for _, name in ipairs({ "ydotoold-virtual-device", "ydotoold-virtual-device-1" }) do
    hl.device({ name = name, scroll_factor = 0.75 })
end

hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "down",       action = "close" })
hl.gesture({ fingers = 3, direction = "up",         action = "fullscreen" })
hl.gesture({ fingers = 3, direction = "left",       action = "float" })
