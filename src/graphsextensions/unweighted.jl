using Graphs: Graphs, AbstractGraph, Edge, SimpleGraph, complete_graph, degree, edges,
    edgetype, is_directed, is_tree, kruskal_mst, ne, neighbors, nv, outneighbors, rem_edge!,
    vertices

# Shortest paths, eccentricities and Steiner trees of graphs with unit edge weights, by
# breadth-first search rather than the Dijkstra search Graphs.jl uses for any weights.

# The parent of each vertex in a breadth-first search tree from `source` and its distance
# from `source`, both `0` at `source` and at vertices it cannot reach (which have a
# `typemax(Int)` distance).
function bfs_parents_and_dists(graph::AbstractGraph{T}, source::Integer) where {T}
    parents = zeros(T, nv(graph))
    dists = fill(typemax(Int), nv(graph))
    parents[source], dists[source] = source, 0
    queue = T[source]
    head = 1
    while head <= length(queue)
        u = queue[head]
        head += 1
        for w in outneighbors(graph, u)
            iszero(parents[w]) || continue
            parents[w], dists[w] = u, dists[u] + 1
            push!(queue, w)
        end
    end
    parents[source] = 0
    return parents, dists
end

# A shortest path from `source` to `destination` as a list of edges, empty if they are
# the same vertex or there is no path, like `Graphs.a_star`.
function bfs_shortest_path(
        graph::AbstractGraph{T},
        source::Integer,
        destination::Integer
    ) where {T}
    parents, _ = bfs_parents_and_dists(graph, source)
    path = Edge{T}[]
    (source == destination || iszero(parents[destination])) && return path
    v = destination
    while v != source
        push!(path, Edge{T}(parents[v], v))
        v = parents[v]
    end
    return reverse!(path)
end

# The eccentricity of every vertex of an undirected tree, from three searches rather
# than one per vertex: the eccentricity of a vertex of a tree is its distance to the
# farther end of a longest path.
function tree_eccentricities(tree::AbstractGraph)
    _, dists = bfs_parents_and_dists(tree, first(vertices(tree)))
    _, dists_u = bfs_parents_and_dists(tree, argmax(dists))
    _, dists_v = bfs_parents_and_dists(tree, argmax(dists_u))
    return max.(dists_u, dists_v)
end

# The center of the undirected `tree`: the one or two middle vertices of a longest path.
function tree_center(tree::AbstractGraph{T}) where {T}
    dists, queue = fill(-1, nv(tree)), T[]
    u = bfs_farthest!(dists, queue, tree, first(vertices(tree)))
    bfs!(dists, queue, tree, u)
    # Walk back to `u`: in a tree, one neighbor of each vertex is a step closer to it.
    path = [last(queue)]
    while last(path) != u
        v = last(path)
        push!(path, first(w for w in neighbors(tree, v) if dists[w] == dists[v] - 1))
    end
    d = length(path) - 1
    return sort!(unique!([path[d ÷ 2 + 1], path[(d + 1) ÷ 2 + 1]]))
end

# The edges of `Graphs.steiner_tree`, in the same order, with breadth-first searches from
# the terminals in place of its Dijkstra searches.
function unweighted_steiner_tree_edges(
        graph::AbstractGraph{T},
        terminals::Vector{<:Integer}
    ) where {T}
    terminals = unique!(T.(terminals))
    nterminals = length(terminals)
    nterminals <= 1 && return Edge{T}[]
    terminal_index = zeros(Int, nv(graph))
    terminal_index[terminals] = eachindex(terminals)
    # Only the paths from each terminal to the later ones are used, so each search stops
    # once it reaches them.
    parents = zeros(T, nv(graph), nterminals - 1)
    terminal_dists = zeros(Int, nterminals, nterminals)
    dists, queue = Vector{Int}(undef, nv(graph)), T[]
    for i in 1:(nterminals - 1)
        source = terminals[i]
        parents[source, i], dists[source] = source, 0
        empty!(queue)
        push!(queue, source)
        head, nfound = 1, 0
        while head <= length(queue) && nfound < nterminals - i
            u = queue[head]
            head += 1
            for w in outneighbors(graph, u)
                iszero(parents[w, i]) || continue
                parents[w, i], dists[w] = u, dists[u] + 1
                push!(queue, w)
                j = terminal_index[w]
                if j > i
                    terminal_dists[i, j] = terminal_dists[j, i] = dists[w]
                    nfound += 1
                end
            end
        end
        nfound == nterminals - i ||
            throw(ArgumentError("The terminals of a Steiner tree must be connected."))
    end
    # Join the terminals by a minimum spanning tree of their distances, and replace each
    # of its edges by a shortest path.
    paths = Edge{T}[]
    for e in kruskal_mst(complete_graph(nterminals), terminal_dists)
        i = src(e)
        s, t = terminals[i], terminals[dst(e)]
        while t != s
            t_next = parents[t, i]
            push!(paths, Edge{T}(minmax(t_next, t)...))
            t = t_next
        end
    end
    # Number the vertices of the paths `1:n` in increasing order, which keeps the order of
    # the edges and so the tree `kruskal_mst` picks.
    path_vertices = sort!(unique!([v for e in paths for v in (src(e), dst(e))]))
    labels = zeros(T, nv(graph))
    labels[path_vertices] = eachindex(path_vertices)
    paths = map(e -> Edge{T}(labels[src(e)], labels[dst(e)]), paths)
    tree = SimpleGraph(kruskal_mst(SimpleGraph(paths)))
    # Prune the branches that end in a vertex other than a terminal.
    is_terminal = falses(nv(tree))
    is_terminal[labels[terminals]] .= true
    leaves = [v for v in vertices(tree) if degree(tree, v) == 1 && !is_terminal[v]]
    while !isempty(leaves)
        leaf = pop!(leaves)
        for v in collect(neighbors(tree, leaf))
            rem_edge!(tree, v, leaf)
            degree(tree, v) == 1 && !is_terminal[v] && push!(leaves, v)
        end
    end
    return [Edge{T}(path_vertices[src(e)], path_vertices[dst(e)]) for e in edges(tree)]
end

# The vertices reachable from `root` in depth-first post-order, visiting the
# `outneighbors` of each vertex in order, and the parent of each vertex in the
# depth-first tree (`root` for `root`, `0` for vertices it does not reach).
function dfs_post_order(graph::AbstractGraph{T}, root::Integer) where {T}
    parents = zeros(T, nv(graph))
    order = dfs_post_order!(T[], parents, ones(Int, nv(graph)), graph, root)
    return order, parents
end

# `dfs_post_order` appending to `order`, with `parents` and `next` reused across calls
# from roots in different components.
function dfs_post_order!(order, parents, next, graph::AbstractGraph, root::Integer)
    parents[root] = root
    stack = [root]
    while !isempty(stack)
        u = stack[end]
        ns = outneighbors(graph, u)
        k = next[u]
        while k <= length(ns) && !iszero(parents[ns[k]])
            k += 1
        end
        next[u] = k + 1
        if k <= length(ns)
            parents[ns[k]] = u
            push!(stack, ns[k])
        else
            pop!(stack)
            push!(order, u)
        end
    end
    return order
end

# The root `default_root_vertex` picks for each tree of `forest`, in the order of the
# trees' first vertices: the vertex farthest from the vertex farthest from the first one.
function default_tree_roots(forest::AbstractGraph)
    dists, queue, reached = fill(-1, nv(forest)), Int[], falses(nv(forest))
    roots = Int[]
    for s in vertices(forest)
        reached[s] && continue
        farthest = bfs_farthest!(dists, queue, forest, s)
        reached[queue] .= true
        push!(roots, bfs_farthest!(dists, queue, forest, farthest))
    end
    return roots
end

# The edges of the trees of `forest`, each swept inwards to its root in depth-first
# post-order and then back outwards. The trees are taken in the order of `roots`,
# skipping a root whose tree was already swept.
function tree_sweep_edges(forest::AbstractGraph, roots)
    E = edgetype(forest)
    parents, next, order = zeros(Int, nv(forest)), ones(Int, nv(forest)), Int[]
    sweeps = sizehint!(E[], 2 * ne(forest))
    for root in roots
        iszero(parents[root]) || continue
        dfs_post_order!(empty!(order), parents, next, forest, root)
        pop!(order)
        inwards = length(sweeps) .+ (1:length(order))
        append!(sweeps, (E(code, parents[code]) for code in order))
        append!(sweeps, (reverse(sweeps[k]) for k in reverse(inwards)))
    end
    return sweeps
end

# Breadth-first search from `source` that records distances in `dists` (`-1` for
# vertices not yet reached) and, if given, the search tree in `parents`. The vertices
# it reaches are left in `queue`, level by level. With `parents`, each level is sorted
# before it is expanded, as in `Graphs.bfs_parents`, so the tree is the one
# `Graphs.bfs_tree` gives. The distances do not depend on the order.
function bfs!(dists, queue, graph::AbstractGraph, source::Integer, parents = nothing)
    empty!(queue)
    push!(queue, source)
    dists[source] = 0
    isnothing(parents) || (parents[source] = source)
    head = 1
    level_end = 1
    while head <= length(queue)
        if !isnothing(parents) && head > level_end
            sort!(view(queue, head:length(queue)))
            level_end = length(queue)
        end
        u = queue[head]
        head += 1
        for w in outneighbors(graph, u)
            dists[w] < 0 || continue
            dists[w] = dists[u] + 1
            isnothing(parents) || (parents[w] = u)
            push!(queue, w)
        end
    end
    return queue
end

# The vertex farthest from `source`, the smallest one among ties. `dists` must be all
# `-1`, and is left that way.
function bfs_farthest!(dists, queue, graph::AbstractGraph, source::Integer)
    bfs!(dists, queue, graph, source)
    farthest = source
    for v in queue
        if dists[v] > dists[farthest] || (dists[v] == dists[farthest] && v < farthest)
            farthest = v
        end
    end
    dists[queue] .= -1
    return farthest
end

# The parents in a breadth-first spanning forest of the undirected `graph`, with each
# vertex its own parent at the roots. Each tree is rooted at the vertex farthest from
# the vertex farthest from the first vertex of its component, as in
# `default_root_vertex`.
function bfs_forest_parents(graph::AbstractGraph{T}) where {T}
    dists = fill(-1, nv(graph))
    parents = zeros(T, nv(graph))
    queue = T[]
    for s in vertices(graph)
        iszero(parents[s]) || continue
        root = bfs_farthest!(dists, queue, graph, bfs_farthest!(dists, queue, graph, s))
        bfs!(dists, queue, graph, root, parents)
        dists[queue] .= -1
    end
    return parents
end
