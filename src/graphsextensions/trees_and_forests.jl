using Graphs: IsDirected, SimpleGraph, inneighbors, nv, vertices
using SimpleTraits: SimpleTraits, @traitfn, Not

abstract type SpanningTreeAlgorithm end

struct BFS <: SpanningTreeAlgorithm end
struct RandomBFS <: SpanningTreeAlgorithm end
struct DFS <: SpanningTreeAlgorithm end

default_spanning_tree_alg() = BFS()

"""
    default_root_vertex(graph::AbstractGraph)

A vertex of `graph` to use as the default root for spanning tree constructions and
tree traversals.

For an undirected `graph`, it is a vertex with high eccentricity, chosen to balance
how far it is from the rest of `graph` against the cost of finding it. The current
implementation returns the vertex farthest from the vertex farthest from the first
vertex of `graph`, found with two breadth-first searches, which on a tree is a vertex
of maximum eccentricity. For a vertex of maximum eccentricity, use

```julia
last(findmax(eccentricities(graph)))
```

instead, which runs a breadth-first search from every vertex.

For a directed `graph`, it is a vertex with no incoming edges, such as the root of a
tree directed away from its root. If every vertex has an incoming edge, it is chosen
as for the undirected version of `graph`.

Which vertex is returned is subject to change, so code should not rely on it.
"""
function default_root_vertex end

@traitfn function default_root_vertex(graph::AbstractGraph::(!IsDirected))
    dists, queue = fill(-1, nv(graph)), eltype(graph)[]
    farthest = bfs_farthest!(dists, queue, graph, first(vertices(graph)))
    return bfs_farthest!(dists, queue, graph, farthest)
end

@traitfn function default_root_vertex(graph::AbstractGraph::IsDirected)
    for vertex in vertices(graph)
        isempty(inneighbors(graph, vertex)) && return vertex
    end
    return default_root_vertex(SimpleGraph(graph))
end
