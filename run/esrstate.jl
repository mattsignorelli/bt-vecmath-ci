using Serialization
for f in ARGS
  r = deserialize(f)
  for k in sort(filter(k -> startswith(k, "ESR"), collect(keys(r))))
    x = r[k]
    println(basename(f), " | ", k, " | state ", x isa Tuple ? Int.(x[2]) : x)
  end
end
