# Validation only (runner): cells.jl plus neighbours of the replacement cells, to show the margin
# of the chosen parameters: bends with e1 = e2 = 0.04, 0.06; the strong MatrixKick FODO at
# Kn1 = 14.48 (band centre, fill2's) with ampS, and at 14.5 with amp0 / 100 transversally
include(joinpath(ENV["S"], "cells.jl"))
sfodo2(K) = [Quadrupole(L=1.0, Kn1=K), D(0.5), Quadrupole(L=1.0, Kn1=-K), D(0.5)]
for ee in (0.04, 0.06)
  t = lpad(round(Int, 100ee), 2, '0')
  MCASES["bend BK he cylF e$t"] = (() -> bl([sb(e1=ee, e2=ee), D(0.5)]), ampB)
  MCASES["bend Exact he e$t"] = (() -> bl([sb(e1=ee, e2=ee, tracking_method=Exact()), D(0.5)]), ampB)
end
MCASES["quad MK 14.48 ampS"] = (() -> bl(sfodo2(14.48)), ampS)
MCASES["quad MK strong amp0/100"] = (() -> bl(sfodo()), (1e-5, 1e-6, 1e-5, 1e-6, 1e-3, 1e-4))
