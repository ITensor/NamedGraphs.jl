using Graphs: is_directed, nv, vertices

abstract type SpanningTreeAlgorithm end

struct BFS <: SpanningTreeAlgorithm end
struct RandomBFS <: SpanningTreeAlgorithm end
struct DFS <: SpanningTreeAlgorithm end

default_spanning_tree_alg() = BFS()

"""
    default_root_vertex(graph::AbstractGraph)

A vertex far from the rest of `graph`, used as the default root for spanning
tree constructions and tree traversals. It is the vertex farthest from the vertex
farthest from the first vertex of `graph`, found with two breadth-first searches.
On a tree that is a vertex of maximum eccentricity, and on other graphs it is
usually at or close to the maximum. For a directed `graph` it is a vertex of
maximum eccentricity.
"""
function default_root_vertex(graph::AbstractGraph)
    is_directed(graph) && return last(findmax(eccentricities(graph)))
    dists, queue = fill(-1, nv(graph)), eltype(graph)[]
    farthest = bfs_farthest!(dists, queue, graph, first(vertices(graph)))
    return bfs_farthest!(dists, queue, graph, farthest)
end
