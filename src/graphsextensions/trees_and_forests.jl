using Graphs: is_directed, nv, vertices

abstract type SpanningTreeAlgorithm end

struct BFS <: SpanningTreeAlgorithm end
struct RandomBFS <: SpanningTreeAlgorithm end
struct DFS <: SpanningTreeAlgorithm end

default_spanning_tree_alg() = BFS()

"""
    default_root_vertex(graph::AbstractGraph)

A vertex of `graph` with high eccentricity, chosen to balance how far it is from
the rest of `graph` against the cost of finding it. It is the default root for
spanning tree constructions and tree traversals.

The current implementation returns the vertex farthest from the vertex farthest
from the first vertex of `graph`, found with two breadth-first searches, which on
a tree is a vertex of maximum eccentricity. For a directed `graph` it returns a
vertex of maximum eccentricity. This is subject to change, so code should not rely
on which vertex is returned. For a vertex of maximum eccentricity, use

```julia
last(findmax(eccentricities(graph)))
```

instead, which runs a breadth-first search from every vertex.
"""
function default_root_vertex(graph::AbstractGraph)
    is_directed(graph) && return last(findmax(eccentricities(graph)))
    dists, queue = fill(-1, nv(graph)), eltype(graph)[]
    farthest = bfs_farthest!(dists, queue, graph, first(vertices(graph)))
    return bfs_farthest!(dists, queue, graph, farthest)
end
