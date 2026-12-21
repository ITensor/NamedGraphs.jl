using Graphs: IsDirected, SimpleGraph, bfs_tree, connected_components, dfs_tree, edges,
    edgetype, is_directed, ne
using SimpleTraits: SimpleTraits, @traitfn, Not

function default_root_vertex(graph::AbstractNamedGraph)
    is_directed(graph) && return last(findmax(eccentricities(graph)))
    return decoded_vertex(graph, default_root_vertex(encoded_graph(graph)))
end

"""
    spanning_tree(graph::AbstractNamedGraph; alg=default_spanning_tree_alg(), root_vertex=default_root_vertex(graph))
    spanning_tree(alg, graph::AbstractNamedGraph; root_vertex=default_root_vertex(graph))

An undirected spanning tree of the undirected `graph`, grown outwards from
`root_vertex` by the traversal algorithm `alg`. `graph` must be connected. Use
[`spanning_forest`](@ref) if it may not be.

# Examples

```jldoctest
julia> using Graphs: ne, nv

julia> using NamedGraphs: named_grid, spanning_tree

julia> t = spanning_tree(named_grid((2, 2)));

julia> (nv(t), ne(t))
(4, 3)
```
"""
function spanning_tree(
        g::AbstractNamedGraph; alg = default_spanning_tree_alg(),
        root_vertex = default_root_vertex(g)
    )
    return spanning_tree(alg, g; root_vertex)
end

@traitfn function spanning_tree(
        ::BFS, g::AbstractNamedGraph::(!IsDirected); root_vertex = default_root_vertex(g)
    )
    return undirected_graph(bfs_tree(g, root_vertex))
end

@traitfn function spanning_tree(
        ::RandomBFS, g::AbstractNamedGraph::(!IsDirected);
        root_vertex = default_root_vertex(g)
    )
    return undirected_graph(random_bfs_tree(g, root_vertex))
end

@traitfn function spanning_tree(
        ::DFS, g::AbstractNamedGraph::(!IsDirected); root_vertex = default_root_vertex(g)
    )
    return undirected_graph(dfs_tree(g, root_vertex))
end

"""
    spanning_forest(graph::AbstractNamedGraph; spanning_tree=spanning_tree)

A spanning forest of the undirected `graph`: the union of a
[`spanning_tree`](@ref) over each of its connected components. Pass
`spanning_tree` to control how each tree is built.

# Examples

```jldoctest
julia> using Graphs: ne, nv

julia> using NamedGraphs: named_grid, rem_edges, spanning_forest

julia> g = rem_edges(named_grid((2, 2)), [(1, 1) => (2, 1), (1, 2) => (2, 2)]);

julia> f = spanning_forest(g);

julia> (nv(f), ne(f))
(4, 2)
```
"""
function spanning_forest(
        g::AbstractNamedGraph; spanning_tree = spanning_tree
    )
    return reduce(union, (spanning_tree(subgraph(g, vs)) for vs in connected_components(g)))
end

# With the default `spanning_tree`, builds all the trees in one pass over the codes of
# `g` instead of one subgraph per connected component.
function spanning_forest(g::NamedGraph; spanning_tree = spanning_tree)
    if spanning_tree !== NamedGraphs.spanning_tree
        return invoke(spanning_forest, Tuple{AbstractNamedGraph}, g; spanning_tree)
    end
    parents = bfs_forest_parents(encoded_graph(g))
    neighbor_codes = [Int[] for _ in parents]
    for (code, parent_code) in pairs(parents)
        parent_code == code && continue
        push!(neighbor_codes[code], parent_code)
        push!(neighbor_codes[parent_code], code)
    end
    foreach(sort!, neighbor_codes)
    nedges = count(((code, parent_code),) -> parent_code != code, pairs(parents))
    return with_encoded_graph(g, SimpleGraph(nedges, neighbor_codes))
end

"""
    forest_cover(graph::AbstractNamedGraph; spanning_tree=spanning_tree)

A vector of graphs, each a spanning forest over all the vertices of `graph`,
whose edge sets partition the edges of `graph`. The forests are collected
greedily, so their number is an upper bound on the
[arboricity](https://en.wikipedia.org/wiki/Arboricity) rather than the minimum.
"""
function forest_cover(g::AbstractNamedGraph; spanning_tree = spanning_tree)
    g_reduced = similar_dataless_graph(g)
    forests = typeof(g_reduced)[]
    while ne(g_reduced) > 0
        forest = spanning_forest(g_reduced; spanning_tree)
        rem_edges!(g_reduced, edges(forest))
        push!(forests, forest)
    end
    # Narrow the element type if possible.
    return identity.(forests)
end

"""
    forest_cover_edge_sequence(graph::AbstractNamedGraph; root_vertex=default_root_vertex)

An ordering of the edges of `graph` that visits every edge in both directions,
built by sweeping each tree of each forest of [`forest_cover`](@ref) inwards to
its root in [`post_order_dfs_edges`](@ref) order and then back outwards.
`root_vertex` is a function picking the root of each tree, such as
[`default_root_vertex`](@ref).
"""
function forest_cover_edge_sequence(
        g::AbstractNamedGraph; root_vertex = default_root_vertex
    )
    forests = forest_cover(g)
    rv = edgetype(g)[]
    for forest in forests
        trees = [subgraph(forest, vs) for vs in connected_components(forest)]
        for tree in trees
            tree_edges = post_order_dfs_edges(tree, root_vertex(tree))
            push!(rv, vcat(tree_edges, reverse(reverse.(tree_edges)))...)
        end
    end
    return rv
end
