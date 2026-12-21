using Graphs: Graphs, AbstractGraph, Edge, SimpleGraph, complete_graph, degree, is_directed,
    is_tree, kruskal_mst, neighbors, nv, outneighbors, rem_edge!, vertices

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

# `Graphs.steiner_tree` with breadth-first searches from the terminals in place of its
# Dijkstra searches.
function unweighted_steiner_tree(
        graph::AbstractGraph{T},
        terminals::Vector{<:Integer}
    ) where {T}
    length(terminals) == 0 && return SimpleGraph{T}()
    length(terminals) == 1 && return SimpleGraph{T}(first(terminals))
    terminals = unique!(T.(terminals))
    nterminals = length(terminals)
    parents = Matrix{T}(undef, nv(graph), nterminals)
    terminal_dists = Matrix{Int}(undef, nterminals, nterminals)
    for (i, terminal) in enumerate(terminals)
        parents_i, dists_i = bfs_parents_and_dists(graph, terminal)
        all(t -> dists_i[t] < typemax(Int), terminals) ||
            throw(ArgumentError("The terminals of a Steiner tree must be connected."))
        parents[:, i] = parents_i
        terminal_dists[:, i] = dists_i[terminals]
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
    tree = SimpleGraph(kruskal_mst(SimpleGraph(paths)))
    # Prune the branches that end in a vertex other than a terminal.
    is_terminal = falses(nv(tree))
    is_terminal[terminals] .= true
    leaves = [v for v in vertices(tree) if degree(tree, v) == 1 && !is_terminal[v]]
    while !isempty(leaves)
        leaf = pop!(leaves)
        for v in collect(neighbors(tree, leaf))
            rem_edge!(tree, v, leaf)
            degree(tree, v) == 1 && !is_terminal[v] && push!(leaves, v)
        end
    end
    return tree
end
