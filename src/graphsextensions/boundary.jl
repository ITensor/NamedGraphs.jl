using Graphs.SimpleGraphs: AbstractSimpleGraph
using Graphs: AbstractGraph, dst, edgetype, inneighbors, nv, outneighbors, src

# https://en.wikipedia.org/wiki/Boundary_(graph_theory)
"""
    boundary_edges(graph, subgraph_vertices; dir=:out)

The edges of `graph` with one endpoint in `subgraph_vertices` and the other
outside of it. `dir` orients the returned edges as in [`incident_edges`](@ref),
so by default each one points from the vertex inside to the vertex outside.

# Examples

```jldoctest
julia> using NamedGraphs: NamedEdge, boundary_edges, named_grid

julia> g = named_grid((2, 2));

julia> es = boundary_edges(g, [(1, 1), (1, 2)]);

julia> issetequal(es, [NamedEdge((1, 1) => (2, 1)), NamedEdge((1, 2) => (2, 2))])
true
```
"""
function boundary_edges end

# Rarely called, since `AbstractSimpleGraph` and `AbstractNamedGraph` have specialized
# methods. Kept for backwards compatibility with other graph types.
function boundary_edges(graph::AbstractGraph, subgraph_vertices; dir = :out)
    E = edgetype(graph)
    subgraph_vertices_set = Set(subgraph_vertices)
    boundary_es = Vector{E}()
    for subgraph_vertex in subgraph_vertices_set
        for e in incident_edges(graph, subgraph_vertex; dir)
            if src(e) ∉ subgraph_vertices_set || dst(e) ∉ subgraph_vertices_set
                push!(boundary_es, e)
            end
        end
    end
    return boundary_es
end

function boundary_edges(graph::AbstractSimpleGraph, subgraph_vertices; dir = :out)
    dir in (:out, :in, :both) || error("dir = $dir not supported.")
    inside, visited = falses(nv(graph)), falses(nv(graph))
    for vertex in subgraph_vertices
        inside[vertex] = true
    end
    E = edgetype(graph)
    boundary_es = Vector{E}()
    for vertex in subgraph_vertices
        visited[vertex] && continue
        visited[vertex] = true
        if dir ≠ :in
            for neighbor in outneighbors(graph, vertex)
                inside[neighbor] || push!(boundary_es, E(vertex, neighbor))
            end
        end
        if dir ≠ :out
            for neighbor in inneighbors(graph, vertex)
                inside[neighbor] || push!(boundary_es, E(neighbor, vertex))
            end
        end
    end
    return boundary_es
end

# https://en.wikipedia.org/wiki/Boundary_(graph_theory)
# See implementation of `Graphs.neighborhood_dists` as a reference.
function inner_boundary_vertices(graph::AbstractGraph, subgraph_vertices; dir = :out)
    V = vertextype(graph)
    subgraph_vertices_set = Set(subgraph_vertices)
    inner_boundary_vs = Vector{V}()
    for subgraph_vertex in subgraph_vertices_set
        if any(∉(subgraph_vertices_set), _neighbors(graph, subgraph_vertex; dir))
            push!(inner_boundary_vs, subgraph_vertex)
        end
    end
    return inner_boundary_vs
end

# https://en.wikipedia.org/wiki/Boundary_(graph_theory)
# See implementation of `Graphs.neighborhood_dists` as a reference.
function outer_boundary_vertices(graph::AbstractGraph, subgraph_vertices; dir = :out)
    V = vertextype(graph)
    subgraph_vertices_set = Set(subgraph_vertices)
    outer_boundary_vs = Set{V}()
    for subgraph_vertex in subgraph_vertices_set
        foreach(_neighbors(graph, subgraph_vertex; dir)) do subgraph_vertex_neighbor
            if subgraph_vertex_neighbor ∉ subgraph_vertices_set
                push!(outer_boundary_vs, subgraph_vertex_neighbor)
            end
        end
    end
    return [v for v in outer_boundary_vs]
end

function boundary_vertices(graph::AbstractGraph, subgraph_vertices; dir = :out)
    return inner_boundary_vertices(graph, subgraph_vertices; dir)
end
