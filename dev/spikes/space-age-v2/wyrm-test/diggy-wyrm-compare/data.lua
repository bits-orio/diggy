-- Dev only: the vanilla small demolisher's head and segment sheets as
-- AnimationPrototypes (frame = direction of 128), so a script can draw them
-- beside the Magma Wyrm for a like-for-like still (same light, same floor).
local function anim(name, file, scale, shadow)
    local s = util.sprite_load("__space-age__/graphics/entity/lavaslug/lavaslug-" .. file,
        { direction_count = 128, scale = scale, multiply_shift = scale * 2, draw_as_shadow = shadow })
    s.type = "animation"; s.name = name
    s.frame_count = s.direction_count; s.direction_count = nil
    s.animation_speed = 1
    return s
end
-- small demolisher: scale 0.5, segment scales ~1.3 (enemies.lua)
data:extend({
    anim("cmp-demolisher-head", "head", 0.25),
    anim("cmp-demolisher-head-shadow", "head-shadow", 0.25, true),
    anim("cmp-demolisher-segment", "segment", 0.25 * 1.3),
    anim("cmp-demolisher-segment-shadow", "segment-shadow", 0.25 * 1.3, true),
})
