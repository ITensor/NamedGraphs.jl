using Dictionaries: Dictionary
using Graphs.SimpleGraphs: AbstractSimpleGraph, SimpleDiGraph, SimpleGraph
using Graphs: Graphs, AbstractGraph, IsDirected, add_edge!, add_vertex!, bfs_tree, degree,
    dfs_tree, dst, edges, edgetype, has_edge, has_vertex, indegree, is_directed, ne, nv,
    outdegree, outneighbors, rem_edge!, rem_vertex!, src, vertices
using SimpleTraits: SimpleTraits, @traitfn, Not

to_vertices(graph, vertices) = _to_vertices(graph, vertices)
_to_vertices(::AbstractSimpleGraph, vertices) = to_vertices(vertices)
_to_vertices(::AbstractGraph, vertices) = vertices

to_vertices(vertices) = vertices
to_vertices(vertices::AbstractArray) = vec(vertices)
to_vertices(vertices::Integer) = Base.OneTo(vertices)

for (T, GT) in ((:NamedGraph, :SimpleGraph), (:NamedDiGraph, :SimpleDiGraph))
    @eval begin
        struct $T{V} <: AbstractNamedGraph{V}
            encoded_graph::$GT{Int}
            decoded_vertices::Vector{V}
            encoded_vertices::Dictionary{V, Int}
            function $T{V}(graph::AbstractSimpleGraph, vertices) where {V}
                encoded_graph = encoded_graph_type($T)(graph)
                decoded_vertices = collect(V, to_vertices(encoded_graph, vertices))
                @assert length(decoded_vertices) == nv(encoded_graph)
                # `copy` since the `Dictionary` takes ownership of the key vector,
                # which would otherwise alias the `decoded_vertices` field.
                encoded_vertices =
                    Dictionary{V, Int}(copy(decoded_vertices), eachindex(decoded_vertices))
                return new{V}(encoded_graph, decoded_vertices, encoded_vertices)
            end
            # Takes ownership of its arguments, which must already agree.
            function $T{V}(
                    encoded_graph::$GT{Int}, decoded_vertices::Vector{V},
                    encoded_vertices::Dictionary{V, Int}
                ) where {V}
                return new{V}(encoded_graph, decoded_vertices, encoded_vertices)
            end
        end

        # Keeps the codes and the order of `vertices(graph)`, and rebuilds the
        # `Dictionary`, since `copy` of a `Dictionary` shares its keys.
        function Base.copy(graph::$T{V}) where {V}
            encoded_vertices = Dictionary{V, Int}(
                collect(keys(graph.encoded_vertices)), collect(graph.encoded_vertices)
            )
            return $T{V}(
                copy(graph.encoded_graph), copy(graph.decoded_vertices), encoded_vertices
            )
        end

        # AbstractNamedGraph required interface.
        encoded_graph_type(graph_type::Type{<:$T}) = $GT{Int}
    end
end

# Kept out of line so that `encoded_vertex` stays small enough to inline, which
# halves the cost of looking up a vertex.
@noinline function throw_not_vertex(vertex)
    throw(ArgumentError("$(repr(vertex)) is not a vertex of the graph."))
end

for T in (:NamedGraph, :NamedDiGraph)
    @eval begin
        encoded_graph(graph::$T) = graph.encoded_graph
        function get_encoded_vertex(graph::$T, vertex, default)
            return get(graph.encoded_vertices, vertex, default)
        end
        function encoded_vertex(graph::$T, vertex)
            # A single lookup, so that checking membership costs nothing when the
            # vertex is there. Indexing directly would report a missing vertex as a
            # `convert` error from inside Dictionaries.jl.
            code = get_encoded_vertex(graph, vertex, nothing)
            isnothing(code) && throw_not_vertex(vertex)
            return code
        end
        decoded_vertex(graph::$T, code::Integer) = graph.decoded_vertices[code]

        Graphs.vertices(graph::$T) = keys(graph.encoded_vertices)
        Graphs.has_vertex(graph::$T, vertex) = haskey(graph.encoded_vertices, vertex)

        # The values of `encoded_vertices` are the codes, so mapping over it gives the
        # degrees keyed by vertex without looking up any vertex.
        function degrees(graph::$T)
            return map(code -> degree(encoded_graph(graph), code), graph.encoded_vertices)
        end
        function indegrees(graph::$T)
            return map(code -> indegree(encoded_graph(graph), code), graph.encoded_vertices)
        end
        function outdegrees(graph::$T)
            return map(
                code -> outdegree(encoded_graph(graph), code),
                graph.encoded_vertices
            )
        end

        function Graphs.add_vertex!(graph::$T, vertex)
            has_vertex(graph, vertex) && return false
            # `add_vertex!` on the encoded graph fails if the code type is out of
            # space, which must not leave a name mapped to a nonexistent code.
            add_vertex!(encoded_graph(graph)) || return false
            push!(graph.decoded_vertices, vertex)
            insert!(graph.encoded_vertices, vertex, nv(encoded_graph(graph)))
            return true
        end

        function Graphs.rem_vertex!(graph::$T, vertex)
            code = get_encoded_vertex(graph, vertex, nothing)
            isnothing(code) && return false
            # `rem_vertex!` on an `AbstractSimpleGraph` moves the last vertex into
            # the removed slot, so mirror that reassignment in the vertex-code maps.
            rem_simplegraph_vertex!(encoded_graph(graph), code)
            last_vertex = pop!(graph.decoded_vertices)
            delete!(graph.encoded_vertices, vertex)
            if vertex ≠ last_vertex
                graph.decoded_vertices[code] = last_vertex
                graph.encoded_vertices[last_vertex] = code
            end
            return true
        end

        # Faster than the generic versions, which add the edges one at a time.
        similar_graph(graph::$T) = copy(graph)
        similar_dataless_graph(graph::$T) = copy(graph)

        function edge_subgraph_namedgraph(graph::$T, edgelist)
            g = encoded_graph(graph)
            encoded_edges = [encoded_edge(graph, e) for e in edgelist]
            # The codes of the vertices in order of first appearance, sources first.
            codes, positions = Int[], zeros(Int, nv(g))
            for code in Iterators.flatten((src.(encoded_edges), dst.(encoded_edges)))
                iszero(positions[code]) || continue
                push!(codes, code)
                positions[code] = length(codes)
            end
            subgraph = typeof(g)(length(codes))
            for e in encoded_edges
                has_edge(g, e) && add_edge!(subgraph, positions[src(e)], positions[dst(e)])
            end
            return $T(subgraph, graph.decoded_vertices[codes])
        end

        # Built on the codes of `graph` rather than by name, so the vertices of the
        # tree are in code order.
        function bfs_tree_namedgraph(graph::$T, vertex; kwargs...)
            tree = bfs_tree(encoded_graph(graph), encoded_vertex(graph, vertex); kwargs...)
            return NamedDiGraph(tree, graph.decoded_vertices)
        end
        function dfs_tree_namedgraph(graph::$T, vertex; kwargs...)
            tree = dfs_tree(encoded_graph(graph), encoded_vertex(graph, vertex); kwargs...)
            return NamedDiGraph(tree, graph.decoded_vertices)
        end

        # Constructors from `AbstractSimpleGraph`.
        function $T{V}(simple_graph::AbstractSimpleGraph) where {V}
            return $T{V}(simple_graph, vertices(simple_graph))
        end
        function $T(simple_graph::AbstractSimpleGraph, vertices)
            return $T{eltype(vertices)}(simple_graph, vertices)
        end
        $T(simple_graph::AbstractSimpleGraph) = $T(simple_graph, vertices(simple_graph))

        # Constructors from vertex names.
        function $T{V}(vertices) where {V}
            return $T{V}(encoded_graph_type($T)(length(to_vertices(vertices))), vertices)
        end
        $T(vertices) = $T{eltype(vertices)}(vertices)

        # Empty constructors.
        $T{V}() where {V} = $T{V}(V[])
        $T() = $T(Any[])

        # Conversions.
        $T{V}(graph::$T{V}) where {V} = copy(graph)
        function $T{V}(graph::$T) where {V}
            return $T{V}(copy(encoded_graph(graph)), copy(graph.decoded_vertices))
        end
        $T(graph::$T) = $T{vertextype(graph)}(graph)
        Base.convert(graph_type::Type{<:$T}, graph::$T) = graph_type(graph)
    end
end

"""
    NamedGraph(vertices)
    NamedGraph(simple_graph::AbstractSimpleGraph, vertices)

An undirected graph whose vertices are the names in `vertices`, backed by a
`Graphs.SimpleGraph` on the integer vertex codes. When constructed from a
simple graph, the `i`th name corresponds to the vertex `i` of `simple_graph`,
and otherwise the graph starts with no edges.

# Examples

```jldoctest
julia> using Graphs: add_edge!, has_edge, ne, nv, path_graph

julia> using NamedGraphs: NamedGraph

julia> g = NamedGraph(["a", "b", "c", "d"]);

julia> add_edge!(g, "a" => "b")
true

julia> has_edge(g, "b", "a")
true

julia> g = NamedGraph(path_graph(4), ["a", "b", "c", "d"]);

julia> (nv(g), ne(g))
(4, 3)
```
"""
NamedGraph

"""
    NamedDiGraph(vertices)
    NamedDiGraph(simple_graph::AbstractSimpleGraph, vertices)

A directed graph whose vertices are the names in `vertices`, backed by a
`Graphs.SimpleDiGraph` on the integer vertex codes. When constructed from a
simple graph, the `i`th name corresponds to the vertex `i` of `simple_graph`,
and otherwise the graph starts with no edges.

# Examples

```jldoctest
julia> using Graphs: add_edge!, has_edge

julia> using NamedGraphs: NamedDiGraph

julia> g = NamedDiGraph(["a", "b"]);

julia> add_edge!(g, "a" => "b")
true

julia> has_edge(g, "a", "b")
true

julia> has_edge(g, "b", "a")
false
```
"""
NamedDiGraph

# Generic constructor for the named graph type corresponding to an encoded graph.
@traitfn function namedgraph(simple_graph::AbstractSimpleGraph::IsDirected, vertices)
    return NamedDiGraph(simple_graph, vertices)
end
@traitfn function namedgraph(simple_graph::AbstractSimpleGraph::(!IsDirected), vertices)
    return NamedGraph(simple_graph, vertices)
end

function rename_vertices(f::Function, g::AbstractSimpleGraph)
    return error(
        "Can't rename the vertices of a graph of type `$(typeof(g)) <: AbstractSimpleGraph`, try converting to a named graph."
    )
end

# The subgraph induced by the vertices `codes`, whose `k`th vertex is `codes[k]`. Unlike
# `Graphs.induced_subgraph` this does not go through a `Dict` or add the edges one by one.
function induced_encoded_subgraph(graph::SimpleGraph{Int}, codes::Vector{Int})
    position = zeros(Int, nv(graph))
    for (k, code) in enumerate(codes)
        iszero(position[code]) ||
            throw(ArgumentError("Vertices in subgraph list must be unique"))
        position[code] = k
    end
    fadjlist = Vector{Vector{Int}}(undef, length(codes))
    # A self-loop is listed once in its vertex's neighbors, other edges once at each end.
    nlistings, nselfloops = 0, 0
    for (k, code) in enumerate(codes)
        neighbors_k = Int[]
        for neighbor in outneighbors(graph, code)
            p = position[neighbor]
            iszero(p) && continue
            push!(neighbors_k, p)
            nselfloops += p == k
        end
        nlistings += length(neighbors_k)
        fadjlist[k] = sort!(neighbors_k)
    end
    return SimpleGraph{Int}((nlistings + nselfloops) ÷ 2, fadjlist)
end
function induced_encoded_subgraph(graph::SimpleDiGraph{Int}, codes::Vector{Int})
    return first(Graphs.induced_subgraph(graph, codes))
end

for T in (:NamedGraph, :NamedDiGraph)
    @eval function induced_subgraph_namedgraph(graph::$T, subvertices)
        subvertices = to_vertices(graph, subvertices)
        codes = Int[get_encoded_vertex(graph, v, 0) for v in subvertices]
        if any(iszero, codes)
            unknown_vertices = [v for v in subvertices if !has_vertex(graph, v)]
            throw(
                ArgumentError(
                    "Can't take the subgraph induced by vertices that aren't in the graph: $(unknown_vertices)."
                )
            )
        end
        V = eltype(subvertices)
        subgraph = $T{V}(
            induced_encoded_subgraph(encoded_graph(graph), codes),
            collect(V, subvertices)
        )
        return subgraph, nothing
    end
end

directed_graph_type(::Type{<:NamedGraph{V}}) where {V} = NamedDiGraph{V}
directed_graph_type(::Type{<:NamedDiGraph{V}}) where {V} = NamedDiGraph{V}
undirected_graph_type(::Type{<:NamedGraph{V}}) where {V} = NamedGraph{V}
undirected_graph_type(::Type{<:NamedDiGraph{V}}) where {V} = NamedGraph{V}

function directed_namedgraph(graph::NamedGraph)
    return NamedDiGraph(SimpleDiGraph(encoded_graph(graph)), graph.decoded_vertices)
end
function undirected_namedgraph(graph::NamedDiGraph)
    return NamedGraph(SimpleGraph(encoded_graph(graph)), graph.decoded_vertices)
end

# The forest on the vertices of `g` with an edge from each vertex to its parent in
# `parents`, given by code, in which each root is its own parent. It has the codes of
# `g`, so it copies the vertex maps of `g` and owns its new encoded graph rather than
# copying that and rebuilding the maps.
function forest_from_parents(g::NamedGraph{V}, parents) where {V}
    neighbor_codes = [Int[] for _ in parents]
    for (code, parent_code) in pairs(parents)
        parent_code == code && continue
        push!(neighbor_codes[code], parent_code)
        push!(neighbor_codes[parent_code], code)
    end
    foreach(sort!, neighbor_codes)
    nedges = count(((code, parent_code),) -> parent_code != code, pairs(parents))
    encoded_forest = SimpleGraph(nedges, neighbor_codes)
    return NamedGraph{V}(encoded_forest, copy(g.decoded_vertices), copy(g.encoded_vertices))
end

# Without a `spanning_tree` function, builds every tree in one pass over the codes of
# `g` rather than one subgraph per connected component.
function spanning_forest_namedgraph(::Nothing, g::NamedGraph)
    return forest_from_parents(g, bfs_forest_parents(encoded_graph(g)))
end

# The forests built in one pass share the codes of the graph they span, so their edges
# are removed from it by code rather than by name.
function forest_cover_namedgraph(::Nothing, g::NamedGraph)
    g_reduced = copy(g)
    forests = typeof(g)[]
    while ne(g_reduced) > 0
        forest = spanning_forest(g_reduced)
        for e in edges(encoded_graph(forest))
            rem_edge!(encoded_graph(g_reduced), e)
        end
        push!(forests, forest)
    end
    return forests
end

function spanning_tree(::BFS, g::NamedGraph; root_vertex = default_root_vertex(g))
    parents = collect(vertices(encoded_graph(g)))
    root = encoded_vertex(g, root_vertex)
    bfs!(fill(-1, nv(g)), empty(parents), encoded_graph(g), root, parents)
    return forest_from_parents(g, parents)
end
