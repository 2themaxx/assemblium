//@ override _css_pow_f64
// x^y for x > 0, else 0 (the x86 version uses x87 fyl2x / f2xm1)
_css_pow_f64:
    fcmp d0, #0.0
    b.le 1f
    fmov d16, d0
    fmov d17, d1
    bl __pow
    fmov d0, d16
    return
1:  movi v0.2d, #0
    return
