# Small point sets per entry for specials/dispatch/widths: logarithmic in |x| over the domain
# (both signs), Float64 and Float32, seeded
using Random
const DOMAIN = Dict(:sin => (2.0^-30, 2.0^32), :cos => (2.0^-30, 2.0^32), :sincos_s => (2.0^-30, 2.0^32),
                    :sincos_c => (2.0^-30, 2.0^32), :asin => (2.0^-30, 1.0), :acos => (2.0^-30, 1.0),
                    :atan => (2.0^-30, 2.0^60), :exp => (2.0^-30, 708.0), :sinh => (2.0^-30, 709.0),
                    :cosh => (2.0^-30, 709.0), :tanh => (2.0^-30, 20.0), :log => (2.0^-30, 2.0^60))
f32dom(n, a, b) = n in (:exp, :sinh, :cosh) ? (a, 88.0) : n in (:sin, :cos, :sincos_s, :sincos_c) ?
                  (a, 2.0^15) : (a, min(b, 2.0^60))
function pts(n, ::Type{T}, len, seed=1) where {T}
  r = Xoshiro(hash((n, T, seed)))
  a, b = DOMAIN[n]; T === Float32 && ((a, b) = f32dom(n, a, b))
  x = [T(exp2(log2(a) + rand(r) * (log2(b) - log2(a)))) for _ in 1:len]
  n === :log || (x .*= rand(r, (-1, 1), len))
  return x
end
