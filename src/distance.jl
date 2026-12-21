using Dictionaries: Indices
using Graphs: Graphs, dijkstra_shortest_paths, is_directed, is_tree, nv, weights

# The distances from the vertex `code` of the encoded graph `graph`.
encoded_dists(graph, code, distmx) = dijkstra_shortest_paths(graph, code, distmx).dists
function encoded_dists(graph, code, ::Graphs.DefaultDistance)
    return last(bfs_parents_and_dists(graph, code))
end

function eccentricity_namedgraph(graph::AbstractNamedGraph, vertex, distmx)
    code = encoded_vertex(graph, vertex)
    e = maximum(
        encoded_dists(encoded_graph(graph), code, encode_dist_matrix(graph, distmx))
    )
    e == typemax(e) && @warn("Infinite path length detected for vertex $vertex")
    return e
end

function Graphs.eccentricity(graph::AbstractNamedGraph, vertex, distmx = weights(graph))
    return eccentricity_namedgraph(graph, vertex, distmx)
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it. The bound matches Graphs.jl exactly: widening
# `<:Number` to `<:Real` here would leave `Complex` distance matrices
# ambiguous.
function Graphs.eccentricity(
        graph::AbstractNamedGraph,
        vertex::Integer,
        distmx::AbstractMatrix{<:Number} = weights(graph)
    )
    return eccentricity_namedgraph(graph, vertex, distmx)
end

function Graphs.eccentricity(graph::AbstractNamedGraph, vertex, distmx::AbstractMatrix)
    return eccentricity_namedgraph(graph, vertex, distmx)
end

# Graphs.jl reads a lone matrix here as the distance matrix, and returns the
# eccentricity of every vertex. It can do that because its vertices are always
# integers, so the type of this argument is free to carry another meaning. A
# named graph's vertices are arbitrary and may themselves be matrices, so the
# argument stays a vertex and this is the eccentricity of the vertex `vertex`.
# Use `eccentricities` for every vertex. Without this method the call is
# ambiguous with the `AbstractGraph` version.
function Graphs.eccentricity(graph::AbstractNamedGraph, vertex::AbstractMatrix)
    return eccentricity_namedgraph(graph, vertex, weights(graph))
end

# With unit weights, one breadth-first search per vertex sharing its work arrays, or on an
# undirected tree three searches in all.
function eccentricities(graph::AbstractNamedGraph, vs, distmx::Graphs.DefaultDistance)
    g = encoded_graph(graph)
    if !is_directed(graph) && is_tree(g)
        tree_eccs = tree_eccentricities(g)
        return map(vertex -> tree_eccs[encoded_vertex(graph, vertex)], vs)
    end
    dists, queue = fill(-1, nv(g)), eltype(g)[]
    return map(vs) do vertex
        bfs!(dists, queue, g, encoded_vertex(graph, vertex))
        e = length(queue) == nv(g) ? dists[last(queue)] : typemax(Int)
        dists[queue] .= -1
        e == typemax(e) && @warn("Infinite path length detected for vertex $vertex")
        return e
    end
end

function eccentricities_center(eccentricities)
    return keys(filter(==(eccentricities_radius(eccentricities)), eccentricities))
end
function eccentricities_periphery(eccentricities)
    return keys(filter(==(eccentricities_diameter(eccentricities)), eccentricities))
end
eccentricities_radius(eccentricities) = minimum(eccentricities)
eccentricities_diameter(eccentricities) = maximum(eccentricities)

function center_namedgraph(graph::AbstractNamedGraph, distmx)
    return eccentricities_center(eccentricities(graph, vertices(graph), distmx))
end
# On an undirected tree with unit weights, the middle of a longest path.
function center_namedgraph(graph::AbstractNamedGraph, distmx::Graphs.DefaultDistance)
    g = encoded_graph(graph)
    if !is_directed(graph) && is_tree(g)
        return Indices(map(code -> decoded_vertex(graph, code), tree_center(g)))
    end
    return eccentricities_center(eccentricities(graph, vertices(graph), distmx))
end

function Graphs.center(graph::AbstractNamedGraph, distmx = weights(graph))
    return center_namedgraph(graph, distmx)
end

# Fix for ambiguity error with `AbstractGraph`
function Graphs.center(graph::AbstractNamedGraph, distmx::AbstractMatrix)
    return center_namedgraph(graph, distmx)
end

function radius_namedgraph(graph::AbstractNamedGraph, distmx)
    return eccentricities_radius(eccentricities(graph, vertices(graph), distmx))
end

function Graphs.radius(graph::AbstractNamedGraph, distmx = weights(graph))
    return radius_namedgraph(graph, distmx)
end

# Fix for ambiguity error with `AbstractGraph`
function Graphs.radius(graph::AbstractNamedGraph, distmx::AbstractMatrix)
    return radius_namedgraph(graph, distmx)
end

function diameter_namedgraph(graph::AbstractNamedGraph, distmx)
    return eccentricities_diameter(eccentricities(graph, vertices(graph), distmx))
end

function Graphs.diameter(graph::AbstractNamedGraph, distmx = weights(graph))
    return diameter_namedgraph(graph, distmx)
end

# Fixes for ambiguity error with `AbstractGraph`
function Graphs.diameter(graph::AbstractNamedGraph, distmx::AbstractMatrix)
    return diameter_namedgraph(graph, distmx)
end
function Graphs.diameter(graph::AbstractNamedGraph, distmx::Graphs.DefaultDistance)
    return diameter_namedgraph(graph, distmx)
end

function periphery_namedgraph(graph::AbstractNamedGraph, distmx)
    return eccentricities_periphery(eccentricities(graph, vertices(graph), distmx))
end

function Graphs.periphery(graph::AbstractNamedGraph, distmx = weights(graph))
    return periphery_namedgraph(graph, distmx)
end

# Fix for ambiguity error with `AbstractGraph`
function Graphs.periphery(graph::AbstractNamedGraph, distmx::AbstractMatrix)
    return periphery_namedgraph(graph, distmx)
end
