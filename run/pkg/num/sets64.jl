# Float64 point sets per entry of audit.jl and digest.jl: sets64(n) = [(name, count, generator)]
using Random
logu(r, a, b) = (rand(r, Bool) ? -1 : 1) * exp2(log2(a) + rand(r) * (log2(b) - log2(a)))
uni(r, a, b) = a + rand(r) * (b - a)
const BPI4 = big(pi) / 4 # 256 bits
function nearpi4(r, kmax, logk) # near k*pi/4 (all quadrant boundaries and ties), +-0..2 ulp
  k = logk ? round(Int, exp(rand(r) * log(kmax))) : rand(r, 1:kmax)
  x = Float64(k * BPI4)
  for _ in 1:rand(r, 0:2); x = rand(r, Bool) ? nextfloat(x) : prevfloat(x); end
  return rand(r, Bool) ? -x : x
end
function anypos(r)
  while true
    x = reinterpret(Float64, rand(r, UInt64) & 0x7fff_ffff_ffff_ffff); isfinite(x) && return x
  end
end
function sets64(n)
  A = 2^24
  n in (:sin, :cos, :sincos_s, :sincos_c) &&
    return [("logu[2^-30,2^32]", A, r -> logu(r, 2.0^-30, 2.0^32)),
            ("near k*pi/4, log k <= 2^32*4/pi", 2^22, r -> nearpi4(r, floor(Int, 2.0^34 / pi), true)),
            ("near k*pi/4, k <= 2^20", 2^20, r -> nearpi4(r, 2^20, false)),
            ("logu[2^32,1e300] (beyond the limit)", 2^20, r -> logu(r, 2.0^32, 1e300))]
  n in (:asin, :acos) && return [("logu[2^-30,1]", A, r -> logu(r, 2.0^-30, 1.0)),
    ("uni[-1,1]", 2^20, r -> uni(r, -1.0, 1.0)),
    ("+-(1-logu[2^-53,0.5])", 2^18, r -> (rand(r, Bool) ? -1 : 1) * (1 - logu(r, 2.0^-53, 0.5) |> abs))]
  n === :atan && return [("logu[2^-30,2^60]", A, r -> logu(r, 2.0^-30, 2.0^60)),
                         ("uni[-4,4]", 2^20, r -> uni(r, -4.0, 4.0))]
  n === :exp && return [("logu[2^-30,708]", A, r -> logu(r, 2.0^-30, 708.0)),
                        ("uni[-708,709]", 2^20, r -> uni(r, -708.0, 709.0)),
                        ("uni[-746,-708] (subnormal results)", 2^18, r -> uni(r, -746.0, -708.0))]
  n in (:sinh, :cosh) && return [("logu[2^-30,709]", A, r -> logu(r, 2.0^-30, 709.0)),
                                 ("uni[-20,20]", 2^20, r -> uni(r, -20.0, 20.0)),
                                 ("+-uni[709,711] (V: Base per lane)", 2^18, r -> (rand(r, Bool) ? -1 : 1) * uni(r, 709.0, 711.0))]
  n === :tanh && return [("logu[2^-30,20]", A, r -> logu(r, 2.0^-30, 20.0)),
                         ("uni[-20,20]", 2^20, r -> uni(r, -20.0, 20.0))]
  n === :log && return [("any positive finite", A, anypos),
                        ("1+-logu[2^-53,0.5]", 2^20, r -> 1 + logu(r, 2.0^-53, 0.5)),
                        ("uni[0,4]", 2^18, r -> uni(r, 0.0, 4.0))]
end
