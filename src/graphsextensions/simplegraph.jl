using Graphs.SimpleGraphs: AbstractSimpleGraph, SimpleDiGraph, SimpleEdge, SimpleGraph
using SimpleTraits: SimpleTraits, @traitfn, Not

function permute_vertices(graph::AbstractSimpleGraph, permutation)
    return graph[permutation]
end

# https://github.com/JuliaGraphs/Graphs.jl/issues/365
function convert_vertextype(vertextype::Type, graph::AbstractSimpleGraph)
    return not_implemented()
end

convert_vertextype(V::Type, E::Type{<:SimpleEdge}) = SimpleEdge{V}

function convert_vertextype(vertextype::Type, graph::SimpleGraph)
    return SimpleGraph{vertextype}(graph)
end
function convert_vertextype(vertextype::Type, graph::SimpleDiGraph)
    return SimpleDiGraph{vertextype}(graph)
end

directed_graph_type(G::Type{<:SimpleGraph}) = SimpleDiGraph{vertextype(G)}
undirected_graph_type(G::Type{<:SimpleGraph}) = G

directed_graph_type(G::Type{<:SimpleDiGraph}) = G
undirected_graph_type(G::Type{<:SimpleDiGraph}) = SimpleGraph{vertextype(G)}

# `Graphs.rem_vertex!` for a simple graph, which moves the last vertex into the place of
# the removed one, by editing the sorted adjacency lists in place rather than removing and
# re-adding every edge of the last vertex as Graphs.jl does.
function rem_simplegraph_vertex!(g::SimpleGraph, v::Integer)
    adj = g.fadjlist
    n = length(adj)
    for w in adj[v]
        w == v || delete_sorted!(adj[w], v)
    end
    g.ne -= length(adj[v])
    if v != n
        for w in adj[n]
            w == n || replace_last_sorted!(adj[w], v)
        end
        adj[v] = adj[n]
        insorted(n, adj[v]) && replace_last_sorted!(adj[v], v)
    end
    pop!(adj)
    return true
end
function rem_simplegraph_vertex!(g::SimpleDiGraph, v::Integer)
    out, in = g.fadjlist, g.badjlist
    n = length(out)
    for w in out[v]
        w == v || delete_sorted!(in[w], v)
    end
    for w in in[v]
        w == v || delete_sorted!(out[w], v)
    end
    g.ne -= length(out[v]) + length(in[v]) - insorted(v, out[v])
    if v != n
        for w in out[n]
            w == n || replace_last_sorted!(in[w], v)
        end
        for w in in[n]
            w == n || replace_last_sorted!(out[w], v)
        end
        out[v], in[v] = out[n], in[n]
        if insorted(n, out[v])
            replace_last_sorted!(out[v], v)
            replace_last_sorted!(in[v], v)
        end
    end
    pop!(out)
    pop!(in)
    return true
end
delete_sorted!(list, v) = deleteat!(list, searchsortedfirst(list, v))
# `n` is the largest vertex, so it is the last entry of any adjacency list it is in.
function replace_last_sorted!(list, v)
    pop!(list)
    return insert!(list, searchsortedfirst(list, v), v)
end
