using Dictionaries: Dictionary, set!
using Graphs: Graphs, AbstractGraph, AbstractSimpleGraph, IsDirected, SimpleDiGraph,
    SimpleEdge, SimpleGraph, a_star, add_edge!, adjacency_matrix, bfs_parents, blockdiag,
    boruvka_mst, connected_components, degree, edges, has_path, indegree, induced_subgraph,
    inneighbors, is_connected, is_cyclic, kruskal_mst, ne, neighborhood, neighborhood_dists,
    nv, outdegree, prim_mst, rem_edge!, spfa_shortest_paths, vertices, weights
using SimpleTraits: SimpleTraits, @traitfn, Not

"""
    AbstractNamedGraph{V} <: Graphs.AbstractGraph{V}

Abstract type for graphs whose vertices are names of type `V` rather than
contiguous integers. Subtypes implement the Graphs.jl interface in terms of a
graph on integer vertex codes through [`encoded_graph`](@ref),
[`encoded_vertex`](@ref), and [`decoded_vertex`](@ref). The developer interface
page of the documentation covers what a subtype has to define.
"""
abstract type AbstractNamedGraph{V} <: AbstractGraph{V} end

#
# Required for interface
#

"""
    encoded_vertex(graph::AbstractNamedGraph, vertex) -> Int

The vertex of [`encoded_graph(graph)`](@ref encoded_graph) corresponding to
`vertex`, i.e. its code in `graph`. `encoded_vertex(graph, ·)` and
[`decoded_vertex(graph, ·)`](@ref decoded_vertex) are inverse bijections between
`vertices(graph)` and `Base.OneTo(nv(graph))`.

Codes are not stable across mutation: adding or removing vertices may reassign
the codes of other vertices.

# Examples

```jldoctest
julia> using Graphs: path_graph

julia> using NamedGraphs: NamedGraph, decoded_vertex, encoded_vertex

julia> g = NamedGraph(path_graph(3), ["a", "b", "c"]);

julia> encoded_vertex(g, "b")
2

julia> decoded_vertex(g, 2)
"b"
```
"""
encoded_vertex(graph::AbstractNamedGraph, vertex) = not_implemented()
encoded_vertex(graph::AbstractSimpleGraph, vertex) = vertex

# The code of `vertex` in `graph`, or `default` if it is not a vertex of `graph`. A
# subtype that stores its codes in a dictionary can overload it to look `vertex` up
# once rather than twice.
function get_encoded_vertex(graph::AbstractNamedGraph, vertex, default)
    return has_vertex(graph, vertex) ? encoded_vertex(graph, vertex) : default
end

"""
    decoded_vertex(graph::AbstractNamedGraph, code::Integer)

The vertex of `graph` whose code is `code`, i.e. the vertex corresponding to the
vertex `code` of [`encoded_graph(graph)`](@ref encoded_graph). Inverse of
[`encoded_vertex`](@ref).

# Examples

```jldoctest
julia> using Graphs: nv, path_graph

julia> using NamedGraphs: NamedGraph, decoded_vertex

julia> g = NamedGraph(path_graph(3), ["a", "b", "c"]);

julia> [decoded_vertex(g, c) for c in 1:nv(g)]
3-element Vector{String}:
 "a"
 "b"
 "c"
```
"""
decoded_vertex(graph::AbstractNamedGraph, code::Integer) = not_implemented()
decoded_vertex(graph::AbstractSimpleGraph, code::Integer) = code

"""
    encoded_graph(graph::AbstractNamedGraph) -> AbstractGraph{Int}

The graph in coded form: a graph with the same topology as `graph` whose
vertices are the codes `1:nv(graph)` of the vertices of `graph`, i.e. it has
the edge `encoded_vertex(graph, u) => encoded_vertex(graph, v)` if and only if
`graph` has the edge `u => v`.

May be a stored field or a view of `graph`; mutate the graph only through
`graph`.

A type that computes its topology directly rather than storing an integer graph
can return [`EncodedGraphView(graph)`](@ref EncodedGraphView), and must then define
`nv`, `ne`, `has_vertex`, `has_edge`, `edges`, and the neighbor hooks itself,
since the view answers those by asking `graph`.

# Examples

```jldoctest
julia> using Graphs: edges, has_edge, path_graph, vertices

julia> using NamedGraphs: NamedGraph, encoded_graph, encoded_vertex

julia> g = NamedGraph(path_graph(3), ["a", "b", "c"]);

julia> cg = encoded_graph(g)
{3, 2} undirected simple Int64 graph

julia> vertices(cg)
Base.OneTo(3)

julia> collect(edges(cg))
2-element Vector{Graphs.SimpleGraphs.SimpleEdge{Int64}}:
 Edge 1 => 2
 Edge 2 => 3

julia> encoded_vertex(g, "a"), encoded_vertex(g, "b")
(1, 2)

julia> has_edge(cg, 1, 2)
true
```
"""
encoded_graph(graph::AbstractNamedGraph) = not_implemented()
encoded_graph(graph::AbstractSimpleGraph) = graph

Graphs.rem_vertex!(graph::AbstractNamedGraph, vertex) = not_implemented()
Graphs.add_vertex!(graph::AbstractNamedGraph, vertex) = not_implemented()

function rename_vertices(f::Function, graph::AbstractNamedGraph)
    new_vertices = map(c -> f(decoded_vertex(graph, c)), vertices(encoded_graph(graph)))
    return namedgraph(copy(encoded_graph(graph)), new_vertices)
end

#
# Derived interface (overload for performance)
#

"""
    vertices(graph::AbstractNamedGraph) -> Dictionaries.AbstractIndices

The set of vertices of `graph`: a `Dictionaries.AbstractIndices` containing each
vertex exactly once, with fast membership testing. See
[Dictionaries.jl](https://github.com/andyferris/Dictionaries.jl) for that
interface.

The vertices iterate in insertion order: they appear in the order they were
added to the graph, removing a vertex does not reorder the rest, and added
vertices appear at the end. The iteration order therefore does not in general
match the vertex codes after removals, since codes are reassigned. Use
`decoded_vertex` for the vertices in code order, for example
`map(c -> decoded_vertex(graph, c), 1:nv(graph))`.

The output is a live read-only view of the graph: do not mutate it directly,
and do not rely on it (or containers sharing its state) across mutations of
the graph.

# Examples

Removing a vertex does not reorder the rest, but it does reassign codes, so the
two orders come apart:

```jldoctest
julia> using Graphs: nv, path_graph, rem_vertex!, vertices

julia> using NamedGraphs: NamedGraph, decoded_vertex

julia> g = NamedGraph(path_graph(4), ["v1", "v2", "v3", "v4"]);

julia> rem_vertex!(g, "v2");

julia> collect(vertices(g))
3-element Vector{String}:
 "v1"
 "v3"
 "v4"

julia> [decoded_vertex(g, c) for c in 1:nv(g)]
3-element Vector{String}:
 "v1"
 "v4"
 "v3"
```
"""
Graphs.vertices(graph::AbstractNamedGraph) = NamedVerticesView(graph)

# TODO: Is this a good definition? Maybe make it generic to any graph?
function permute_vertices(graph::AbstractNamedGraph, permutation)
    return subgraph(graph, map(c -> decoded_vertex(graph, c), permutation))
end

Graphs.edgetype(graph::AbstractNamedGraph) = edgetype(typeof(graph))
function Graphs.edgetype(graph_type::Type{<:AbstractNamedGraph})
    return NamedEdge{vertextype(graph_type)}
end

# In terms of `encoded_graph_type`
# is_directed(::Type{<:AbstractNamedGraph}) = not_implemented()

convert_vertextype(::Type{V}, g::AbstractNamedGraph{V}) where {V} = g
function convert_vertextype(vertextype::Type, graph::AbstractNamedGraph)
    new_vertices = map(c -> decoded_vertex(graph, c), vertices(encoded_graph(graph)))
    return namedgraph(copy(encoded_graph(graph)), convert(Vector{vertextype}, new_vertices))
end

# `similar_graph(graph)` copies the vertices and edges.
Base.copy(graph::AbstractNamedGraph) = similar_graph(graph)

function Graphs.merge_vertices!(
        graph::AbstractNamedGraph, merge_vertices; merged_vertex = first(merge_vertices)
    )
    return not_implemented()
end

#
# Derived interface
#

encoded_graph_type(graph::AbstractNamedGraph) = typeof(encoded_graph(graph))
encoded_graph_type(T::Type{<:AbstractNamedGraph}) = Base.promote_op(encoded_graph, T)

function Graphs.has_vertex(graph::AbstractNamedGraph, vertex)
    return vertex ∈ vertices(graph)
end

Graphs.SimpleDiGraph(graph::AbstractNamedGraph) = SimpleDiGraph(encoded_graph(graph))

Base.zero(G::Type{<:AbstractNamedGraph}) = G()

# Default, can overload
Base.eltype(graph::AbstractNamedGraph) = eltype(vertices(graph))

"""
    encoded_edge(graph::AbstractNamedGraph, edge) -> AbstractEdge{Int}

The edge of [`encoded_graph(graph)`](@ref encoded_graph) corresponding to `edge`,
i.e. the edge between the codes of the vertices of `edge`.
Inverse of [`decoded_edge`](@ref).

# Examples

```jldoctest
julia> using Graphs: path_graph

julia> using NamedGraphs: NamedEdge, NamedGraph, decoded_edge, encoded_edge

julia> g = NamedGraph(path_graph(3), ["a", "b", "c"]);

julia> ce = encoded_edge(g, NamedEdge("a" => "b"))
Edge 1 => 2

julia> decoded_edge(g, ce)
"a" => "b"
```
"""
function encoded_edge(graph::AbstractNamedGraph, edge::AbstractEdge)
    return edgetype(encoded_graph(graph))(
        encoded_vertex(graph, src(edge)), encoded_vertex(graph, dst(edge))
    )
end

"""
    decoded_edge(graph::AbstractNamedGraph, encoded_edge)

The edge of `graph` corresponding to the edge `encoded_edge` of
[`encoded_graph(graph)`](@ref encoded_graph). Inverse of [`encoded_edge`](@ref).
"""
function decoded_edge(graph::AbstractNamedGraph, encoded_edge::AbstractEdge)
    return edgetype(graph)(
        decoded_vertex(graph, src(encoded_edge)),
        decoded_vertex(graph, dst(encoded_edge))
    )
end

"""
    edges(graph::AbstractNamedGraph) -> Graphs.AbstractEdgeIter

A `Graphs.AbstractEdgeIter` over the edges of `graph`, yielding each edge
exactly once.

It can be iterated, so it works in a `for` loop and with `collect`. `length`
gives the number of edges and `eltype` gives the edge type of the graph,
generally `NamedEdge{V}` for a graph with vertex type `V`. Membership testing
with `in` matches `has_edge`, so on an undirected graph an edge and its reverse
are both members even though iteration yields each edge once. Comparisons
follow the same rule, treating the output as the set of edges of the graph, so
on an undirected graph orientation and repeated edges don't matter: `==`
compares two outputs of `edges`, and `issetequal` and `issubset` also compare
against a collection of edges such as a `Vector` or `Set`. Like a `Set`, the
output is never `==` to a `Vector`, so use `issetequal` for that.

The iteration order is an implementation detail of how the graph stores its
edges and is not part of the interface.

The concrete type is currently `NamedGraphs.NamedEdgeIter`, which may change.

The output is a live view of the graph: do not rely on it across mutations of
the graph.

# Examples

```jldoctest
julia> using Graphs: edges, path_graph

julia> using NamedGraphs: NamedEdge, NamedGraph

julia> g = NamedGraph(path_graph(3), ["a", "b", "c"]);

julia> for e in edges(g)
           println(e)
       end
"a" => "b"
"b" => "c"

julia> length(edges(g))
2

julia> eltype(edges(g))
NamedEdge{String}

julia> collect(edges(g))
2-element Vector{NamedEdge{String}}:
 "a" => "b"
 "b" => "c"

julia> NamedEdge("b" => "a") in edges(g)
true
```
"""
Graphs.edges(graph::AbstractNamedGraph) = NamedEdgeIter(graph)

# Graphs.jl declares these with an `::Integer` vertex, which ties with an
# untyped vertex argument on a graph whose vertices are integers. Both forms are
# therefore defined here, once, and both forward to an `f_namedgraph` hook.
# Subtypes override the hook rather than the Graphs.jl function, so they never
# add a method to a function upstream also defines on `::Integer` and never need
# an `::Integer` disambiguator of their own.
# The vertices of `graph` with the codes `codes`, decoded as they are read.
struct DecodedVertices{V, G <: AbstractGraph{V}, Codes <: AbstractVector{<:Integer}} <:
    AbstractVector{V}
    graph::G
    codes::Codes
end
# Leave out the types of the graph and of the codes, which are implementation details.
function Base.showarg(io::IO, vs::DecodedVertices{V}, toplevel) where {V}
    show(io, DecodedVertices)
    return print(io, "{", V, "}")
end
Base.size(vs::DecodedVertices) = size(vs.codes)
Base.IndexStyle(::Type{<:DecodedVertices}) = IndexLinear()
Base.@propagate_inbounds function Base.getindex(vs::DecodedVertices, i::Int)
    return decoded_vertex(vs.graph, vs.codes[i])
end

for f in [:outneighbors, :inneighbors, :all_neighbors, :neighbors]
    f_namedgraph = Symbol(f, :_namedgraph)
    @eval begin
        function $f_namedgraph(graph::AbstractNamedGraph, vertex)
            encoded_neighbors =
                Graphs.$f(encoded_graph(graph), encoded_vertex(graph, vertex))
            return DecodedVertices(graph, encoded_neighbors)
        end

        Graphs.$f(graph::AbstractNamedGraph, vertex) = $f_namedgraph(graph, vertex)
        Graphs.$f(graph::AbstractNamedGraph, vertex::Integer) = $f_namedgraph(graph, vertex)
    end
end

# Attached to the signature rather than written inside the loop above, so that
# the four functions share one docstring instead of four near-identical ones.
"""
    neighbors(graph::AbstractNamedGraph, vertex) -> AbstractVector

The neighbors of `vertex` in `graph`, as vertex names. On a directed graph these
are the out-neighbors, following the Graphs.jl convention. `inneighbors`,
`outneighbors`, and `all_neighbors` select the other directions and behave the
same way in every other respect.

The result may be a view of the graph's data, so it should only be read, not
modified, and modifying the graph can invalidate it. `collect` it to keep the
neighbors across a modification of the graph.

# Examples

```jldoctest
julia> using Graphs: all_neighbors, inneighbors, neighbors, path_digraph

julia> using NamedGraphs: NamedDiGraph

julia> g = NamedDiGraph(path_digraph(3), ["a", "b", "c"]);

julia> neighbors(g, "b")
1-element NamedGraphs.DecodedVertices{String}:
 "c"

julia> inneighbors(g, "b")
1-element NamedGraphs.DecodedVertices{String}:
 "a"

julia> all_neighbors(g, "b")
2-element NamedGraphs.DecodedVertices{String}:
 "a"
 "c"
```
"""
Graphs.neighbors(graph::AbstractNamedGraph, vertex::Any)

function Graphs.common_neighbors(g::AbstractNamedGraph, u, v)
    return intersect(neighbors(g, u), neighbors(g, v))
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it.
function Graphs.common_neighbors(g::AbstractNamedGraph, u::Integer, v::Integer)
    return intersect(neighbors(g, u), neighbors(g, v))
end

indegree_namedgraph(graph::AbstractNamedGraph, vertex) = length(inneighbors(graph, vertex))
function outdegree_namedgraph(graph::AbstractNamedGraph, vertex)
    return length(outneighbors(graph, vertex))
end

Graphs.indegree(graph::AbstractNamedGraph, vertex) = indegree_namedgraph(graph, vertex)
Graphs.outdegree(graph::AbstractNamedGraph, vertex) = outdegree_namedgraph(graph, vertex)

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.indegree(graph::AbstractNamedGraph, vertex::Integer)
    return indegree_namedgraph(graph, vertex)
end
function Graphs.outdegree(graph::AbstractNamedGraph, vertex::Integer)
    return outdegree_namedgraph(graph, vertex)
end

@traitfn function degree_namedgraph(graph::AbstractNamedGraph::IsDirected, vertex)
    return indegree(graph, vertex) + outdegree(graph, vertex)
end
@traitfn degree_namedgraph(graph::AbstractNamedGraph::(!IsDirected), vertex) = indegree(
    graph, vertex
)

function Graphs.degree(graph::AbstractNamedGraph, vertex)
    return degree_namedgraph(graph::AbstractNamedGraph, vertex)
end

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.degree(graph::AbstractNamedGraph, vertex::Integer)
    return degree_namedgraph(graph::AbstractNamedGraph, vertex)
end

# The leaves are found on the codes, so they come in code order rather than the order
# of `vertices(graph)`.
function leaf_vertices(graph::AbstractNamedGraph)
    return DecodedVertices(graph, leaf_vertices(encoded_graph(graph)))
end

function Graphs.degree_histogram(g::AbstractNamedGraph, degfn = degree)
    hist = Dictionary{Int, Int}()
    for v in vertices(g)        # minimize allocations by
        for d in degfn(g, v)    # iterating over vertices
            set!(hist, d, get(hist, d, 0) + 1)
        end
    end
    return hist
end

function neighborhood_namedgraph(
        graph::AbstractNamedGraph, vertex, d, distmx = weights(graph); dir = :out
    )
    encoded_distmx = encode_dist_matrix(graph, distmx)
    encoded_neighborhood = neighborhood(
        encoded_graph(graph), encoded_vertex(graph, vertex), d, encoded_distmx; dir
    )
    return [decoded_vertex(graph, c) for c in encoded_neighborhood]
end

function Graphs.neighborhood(
        graph::AbstractNamedGraph, vertex, d, distmx = weights(graph); dir = :out
    )
    return neighborhood_namedgraph(graph, vertex, d, distmx; dir)
end

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.neighborhood(
        graph::AbstractNamedGraph, vertex::Integer, d, distmx = weights(graph); dir = :out
    )
    return neighborhood_namedgraph(graph, vertex, d, distmx; dir)
end

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.neighborhood(
        graph::AbstractNamedGraph, vertex::Integer, d, distmx::AbstractMatrix{<:Real};
        dir = :out
    )
    return neighborhood_namedgraph(graph, vertex, d, distmx; dir)
end

function neighborhood_dists_namedgraph(graph::AbstractNamedGraph, vertex, d, distmx; dir)
    encoded_distmx = encode_dist_matrix(graph, distmx)
    encoded_vertices_and_dists = neighborhood_dists(
        encoded_graph(graph), encoded_vertex(graph, vertex), d, encoded_distmx; dir
    )
    return [
        (decoded_vertex(graph, c), dist) for (c, dist) in encoded_vertices_and_dists
    ]
end

function Graphs.neighborhood_dists(
        graph::AbstractNamedGraph, vertex, d, distmx = weights(graph); dir = :out
    )
    return neighborhood_dists_namedgraph(graph, vertex, d, distmx; dir)
end

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.neighborhood_dists(
        graph::AbstractNamedGraph, vertex::Integer, d, distmx = weights(graph); dir = :out
    )
    return neighborhood_dists_namedgraph(graph, vertex, d, distmx; dir)
end

# Fix for ambiguity error with `AbstractGraph` version
function Graphs.neighborhood_dists(
        graph::AbstractNamedGraph, vertex::Integer, d, distmx::AbstractMatrix{<:Real};
        dir = :out
    )
    return neighborhood_dists_namedgraph(graph, vertex, d, distmx; dir)
end

function mincut_namedgraph(graph::AbstractNamedGraph, distmx)
    encoded_distmx = encode_dist_matrix(graph, distmx)
    encoded_parity, bestcut = Graphs.mincut(encoded_graph(graph), encoded_distmx)
    graph_vertices = map(c -> decoded_vertex(graph, c), vertices(encoded_graph(graph)))
    return Dictionary(graph_vertices, encoded_parity), bestcut
end

function Graphs.mincut(graph::AbstractNamedGraph, distmx = weights(graph))
    return mincut_namedgraph(graph, distmx)
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it.
# The bound matches Graphs.jl exactly: widening `<:Number` to `<:Real` here
# would leave `Complex` distance matrices ambiguous.
function Graphs.mincut(graph::AbstractNamedGraph, distmx::AbstractMatrix{<:Number})
    return mincut_namedgraph(graph, distmx)
end

# TODO: Make this more generic?
function partition_vertices(
        graph::AbstractNamedGraph; npartitions = nothing, nvertices_per_partition = nothing,
        kwargs...
    )
    vertex_partitions = partition_vertices(
        encoded_graph(graph); npartitions, nvertices_per_partition, kwargs...
    )
    # TODO: output the reverse of this dictionary (a Vector of Vector
    # of the vertices in each partition).
    # return Dictionary(vertices(g), partitions)
    return map(vertex_partitions) do vertex_partition
        return map(c -> decoded_vertex(graph, c), vertex_partition)
    end
end

# The default heuristic of `a_star`, a type of its own so that a search with unit weights
# and no heuristic can be recognized and done breadth first.
struct ZeroHeuristic{T} end
(::ZeroHeuristic{T})(vertex) where {T} = zero(T)

function encoded_a_star(graph, source, destination, distmx, heuristic)
    # The encoded graph has integer vertices, so the inner search returns `SimpleEdge`s
    # regardless of the edge type requested for the output.
    return a_star(graph, source, destination, distmx, heuristic, SimpleEdge)
end
function encoded_a_star(
        graph, source, destination, ::Graphs.DefaultDistance, ::ZeroHeuristic
    )
    return bfs_shortest_path(graph, source, destination)
end

function a_star_namedgraph(
        graph::AbstractNamedGraph,
        source,
        destination,
        distmx = weights(graph),
        heuristic = ZeroHeuristic{eltype(distmx)}(),
        edgetype_to_return = edgetype(graph)
    )
    encoded_shortest_path = encoded_a_star(
        encoded_graph(graph),
        encoded_vertex(graph, source),
        encoded_vertex(graph, destination),
        encode_dist_matrix(graph, distmx),
        heuristic
    )
    return map(encoded_shortest_path) do encoded_edge
        edge = decoded_edge(graph, encoded_edge)
        # Build from the endpoints rather than converting, so edge types other
        # than `edgetype(graph)` do not need a constructor taking a `NamedEdge`.
        return edgetype_to_return(src(edge), dst(edge))
    end
end

function Graphs.a_star(
        graph::AbstractNamedGraph,
        source,
        destination,
        distmx = weights(graph),
        heuristic = ZeroHeuristic{eltype(distmx)}(),
        edgetype_to_return = edgetype(graph)
    )
    return a_star_namedgraph(
        graph, source, destination, distmx, heuristic, edgetype_to_return
    )
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is not
# ambiguous with it. `distmx` is left unbounded because Graphs.jl does not
# constrain its element type here.
function Graphs.a_star(
        graph::AbstractNamedGraph,
        source::Integer,
        destination::Integer,
        distmx::AbstractMatrix = weights(graph),
        heuristic = ZeroHeuristic{eltype(distmx)}(),
        edgetype_to_return::Type{<:AbstractEdge} = edgetype(graph)
    )
    return a_star_namedgraph(
        graph, source, destination, distmx, heuristic, edgetype_to_return
    )
end

function spfa_shortest_paths_namedgraph(graph::AbstractNamedGraph, vertex, distmx)
    encoded_distmx = encode_dist_matrix(graph, distmx)
    encoded_shortest_paths = spfa_shortest_paths(
        encoded_graph(graph), encoded_vertex(graph, vertex), encoded_distmx
    )
    graph_vertices = map(c -> decoded_vertex(graph, c), vertices(encoded_graph(graph)))
    return Dictionary(graph_vertices, encoded_shortest_paths)
end

function Graphs.spfa_shortest_paths(
        graph::AbstractNamedGraph, vertex, distmx = weights(graph)
    )
    return spfa_shortest_paths_namedgraph(graph, vertex, distmx)
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it.
function Graphs.spfa_shortest_paths(
        graph::AbstractNamedGraph,
        vertex::Integer,
        distmx::AbstractMatrix{<:Number} = weights(graph)
    )
    return spfa_shortest_paths_namedgraph(graph, vertex, distmx)
end

function Graphs.boruvka_mst(
        g::AbstractNamedGraph, distmx::AbstractMatrix{<:Real} = weights(g); minimize = true
    )
    encoded_mst, weights = boruvka_mst(encoded_graph(g), distmx; minimize)
    return map(e -> decoded_edge(g, e), encoded_mst), weights
end

function Graphs.kruskal_mst(
        g::AbstractNamedGraph, distmx::AbstractMatrix{<:Real} = weights(g); minimize = true
    )
    encoded_mst = kruskal_mst(encoded_graph(g), distmx; minimize)
    return map(e -> decoded_edge(g, e), encoded_mst)
end

function Graphs.prim_mst(g::AbstractNamedGraph, distmx::AbstractMatrix{<:Real} = weights(g))
    encoded_mst = prim_mst(encoded_graph(g), distmx)
    return map(e -> decoded_edge(g, e), encoded_mst)
end

function Graphs.add_edge!(graph::AbstractNamedGraph, edge)
    e = edgetype(graph)(edge)
    s = get_encoded_vertex(graph, src(e), nothing)
    isnothing(s) && return false
    d = get_encoded_vertex(graph, dst(e), nothing)
    isnothing(d) && return false
    return add_edge!(encoded_graph(graph), edgetype(encoded_graph(graph))(s, d))
end
Graphs.add_edge!(g::AbstractNamedGraph, src, dst) = add_edge!(g, edgetype(g)(src, dst))

"""
    add_edge(graph::AbstractNamedGraph, edge)

A copy of `graph` with `edge` added, leaving `graph` itself alone. An edge naming
a vertex that `graph` does not have is not added.

See also [`add_edges`](@ref) and `Graphs.add_edge!` for the in-place form.

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: NamedGraph, add_edge

julia> g = NamedGraph(["a", "b"]);

julia> h = add_edge(g, "a" => "b");

julia> (ne(g), ne(h))
(0, 1)
```
"""
function add_edge(g::AbstractNamedGraph, edge)
    g = copy(g)
    add_edge!(g, edgetype(g)(edge))
    return g
end

"""
    add_edges!(graph::AbstractNamedGraph, edges)

Add `edges` to `graph` in place, returning how many were added. An edge already
in `graph`, or one naming a vertex `graph` does not have, is not added and does
not count, following `Graphs.add_edge!`.

See also [`add_edges`](@ref) for the non-mutating form.

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: NamedGraph, add_edges!

julia> g = NamedGraph(["a", "b", "c"]);

julia> add_edges!(g, ["a" => "b", "b" => "c"])
2

julia> add_edges!(g, ["a" => "b", "a" => "z"])
0

julia> ne(g)
2
```
"""
function add_edges!(g::AbstractNamedGraph, edges)
    return count(e -> add_edge!(g, edgetype(g)(e)), edges)
end

"""
    add_edges(graph::AbstractNamedGraph, edges)

A copy of `graph` with `edges` added. See also [`add_edges!`](@ref).

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: NamedGraph, add_edges

julia> g = NamedGraph(["a", "b", "c"]);

julia> h = add_edges(g, ["a" => "b", "b" => "c"]);

julia> (ne(g), ne(h))
(0, 2)
```
"""
function add_edges(g::AbstractNamedGraph, edges)
    g = copy(g)
    add_edges!(g, edges)
    return g
end

# Hook so the `::Integer` disambiguator below does not repeat the body. The name
# is `Symbol(f, :_namedgraph)` like the other hooks, keeping the bang where the
# function name has it rather than special-casing mutating functions.
function add_vertices!_namedgraph(graph::AbstractNamedGraph, vs)
    return count(v -> add_vertex!(graph, v), vs)
end

"""
    add_vertices!(graph::AbstractNamedGraph, vs)

Add the vertices `vs` to `graph` in place, returning how many were added. A vertex
already in `graph` is not added and does not count.

This is a method of `Graphs.add_vertices!`, whose other form takes a count of
vertices to append. A named graph cannot invent names, so an integer here is a
vertex name rather than a count.

# Examples

```jldoctest
julia> using Graphs: add_vertices!, vertices

julia> using NamedGraphs: NamedGraph

julia> g = NamedGraph([1, 2, 3]);

julia> add_vertices!(g, [3, 4])
1

julia> collect(vertices(g))
4-element Vector{Int64}:
 1
 2
 3
 4

julia> add_vertices!(g, 5) # Integers are iterable, so equivalent to add_vertices!(g, [5])
1
```
"""
Graphs.add_vertices!(graph::AbstractNamedGraph, vs) = add_vertices!_namedgraph(graph, vs)
# Disambiguates against `Graphs.add_vertices!(::AbstractGraph, ::Integer)`, whose
# integer is a count of vertices to append. A named graph cannot invent names, so
# that reading is undefined here and the integer is a vertex name instead, as
# everywhere else an integer sits in a vertex position. Deliberately not an error:
# an integer in a vertex position is a name throughout this interface, and making
# this one spelling the exception would be the surprise.
function Graphs.add_vertices!(graph::AbstractNamedGraph, vertex::Integer)
    return add_vertices!_namedgraph(graph, vertex)
end

"""
    rem_vertices!(graph::AbstractNamedGraph, vs)

Remove the vertices `vs` from `graph` in place, along with their incident edges,
returning how many were removed. A vertex not in `graph` does not count.

This is a method of `Graphs.rem_vertices!`, and it deliberately differs from the
`Graphs.SimpleGraph` and `SimpleDiGraph` methods, the only ones Graphs.jl
provides, which throw for a vertex outside `1:nv(graph)` and return a vector
mapping new vertex labels back to old ones. Named vertices are stable under
removal, so there is nothing to map, and a name that is not present is simply not
removed.

# Examples

```jldoctest
julia> using Graphs: ne, rem_vertices!, vertices

julia> using NamedGraphs: named_path_graph

julia> g = named_path_graph(3);

julia> rem_vertices!(g, [2, 4])
1

julia> (collect(vertices(g)), ne(g))
([1, 3], 0)
```
"""
function Graphs.rem_vertices!(graph::AbstractNamedGraph, vs)
    # `collect` because `vs` is commonly `vertices(graph)`, a live view that removing
    # from the graph invalidates mid-iteration, which silently leaves vertices behind
    # and returns too small a count. `Graphs.rem_vertices!` copies for the same reason.
    return count(v -> rem_vertex!(graph, v), collect(vs))
end

"""
    add_vertex(graph::AbstractNamedGraph, vertex)

A copy of `graph` with `vertex` added, leaving `graph` itself alone. A vertex
already in `graph` is not added again.

See also [`add_vertices`](@ref) and `Graphs.add_vertex!` for the in-place form.

# Examples

```jldoctest
julia> using Graphs: nv

julia> using NamedGraphs: NamedGraph, add_vertex

julia> g = NamedGraph(["a", "b"]);

julia> h = add_vertex(g, "c");

julia> (nv(g), nv(h))
(2, 3)
```
"""
function add_vertex(g::AbstractNamedGraph, vertex)
    g = copy(g)
    add_vertex!(g, vertex)
    return g
end

"""
    rem_vertex(graph::AbstractNamedGraph, vertex)

A copy of `graph` with `vertex` removed along with its incident edges, leaving
`graph` itself alone.

See also [`rem_vertices`](@ref) and `Graphs.rem_vertex!` for the in-place form.

# Examples

```jldoctest
julia> using Graphs: nv

julia> using NamedGraphs: named_path_graph, rem_vertex

julia> g = named_path_graph(3);

julia> h = rem_vertex(g, 2);

julia> (nv(g), nv(h))
(3, 2)
```
"""
function rem_vertex(g::AbstractNamedGraph, vertex)
    g = copy(g)
    rem_vertex!(g, vertex)
    return g
end

"""
    add_vertices(graph::AbstractNamedGraph, vs)

A copy of `graph` with the vertices `vs` added.

# Examples

```jldoctest
julia> using Graphs: nv

julia> using NamedGraphs: NamedGraph, add_vertices

julia> g = NamedGraph(["a", "b"]);

julia> h = add_vertices(g, ["c", "d"]);

julia> (nv(g), nv(h))
(2, 4)
```
"""
function add_vertices(graph::AbstractNamedGraph, vs)
    graph = copy(graph)
    Graphs.add_vertices!(graph, vs)
    return graph
end

"""
    rem_vertices(graph::AbstractNamedGraph, vs)

A copy of `graph` with the vertices `vs` removed, along with their incident edges.

# Examples

```jldoctest
julia> using Graphs: nv

julia> using NamedGraphs: named_path_graph, rem_vertices

julia> g = named_path_graph(3);

julia> h = rem_vertices(g, [2]);

julia> (nv(g), nv(h))
(3, 2)
```
"""
function rem_vertices(graph::AbstractNamedGraph, vs)
    graph = copy(graph)
    Graphs.rem_vertices!(graph, vs)
    return graph
end

"""
    empty_graph(graph::AbstractNamedGraph)

A copy of `graph` with all of its vertices and edges removed. See also
[`edgeless_graph`](@ref), which keeps the vertices.

# Examples

```jldoctest
julia> using Graphs: ne, nv

julia> using NamedGraphs: empty_graph, named_path_graph

julia> g = empty_graph(named_path_graph(3));

julia> (nv(g), ne(g))
(0, 0)
```
"""
function empty_graph(graph::AbstractNamedGraph)
    return rem_vertices(graph, vertices(graph))
end

function Graphs.rem_edge!(graph::AbstractNamedGraph, edge)
    e = edgetype(graph)(edge)
    s = get_encoded_vertex(graph, src(e), nothing)
    isnothing(s) && return false
    d = get_encoded_vertex(graph, dst(e), nothing)
    isnothing(d) && return false
    return rem_edge!(encoded_graph(graph), edgetype(encoded_graph(graph))(s, d))
end

"""
    rem_edge(graph::AbstractNamedGraph, edge)

A copy of `graph` with `edge` removed, leaving the vertices and `graph` itself
alone.

See also [`rem_edges`](@ref) and `Graphs.rem_edge!` for the in-place form.

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: named_path_graph, rem_edge

julia> g = named_path_graph(3);

julia> h = rem_edge(g, 1 => 2);

julia> (ne(g), ne(h))
(2, 1)
```
"""
function rem_edge(g::AbstractNamedGraph, edge)
    g = copy(g)
    rem_edge!(g, edgetype(g)(edge))
    return g
end

"""
    rem_edges!(graph::AbstractNamedGraph, edges)

Remove `edges` from `graph` in place, leaving its vertices alone and returning
how many were removed. An edge not in `graph` does not count, following
`Graphs.rem_edge!`.

See also [`rem_edges`](@ref) for the non-mutating form.

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: named_path_graph, rem_edges!

julia> g = named_path_graph(3);

julia> rem_edges!(g, [1 => 2, 1 => 3])
1

julia> ne(g)
1
```
"""
function rem_edges!(g::AbstractNamedGraph, edges)
    return count(e -> rem_edge!(g, edgetype(g)(e)), edges)
end

"""
    rem_edges(graph::AbstractNamedGraph, edges)

A copy of `graph` with `edges` removed. See also
[`rem_edges!`](@ref rem_edges!(::AbstractNamedGraph, ::Any)).

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: named_path_graph, rem_edges

julia> g = named_path_graph(3);

julia> h = rem_edges(g, [1 => 2]);

julia> (ne(g), ne(h))
(2, 1)
```
"""
function rem_edges(g::AbstractNamedGraph, edges)
    g = copy(g)
    rem_edges!(g, edges)
    return g
end

"""
    edgeless_graph(graph::AbstractNamedGraph)

A copy of `graph` with all of its edges removed, keeping its vertices. See also
[`empty_graph`](@ref), which removes the vertices as well.

# Examples

```jldoctest
julia> using Graphs: ne, nv

julia> using NamedGraphs: edgeless_graph, named_path_graph

julia> g = edgeless_graph(named_path_graph(3));

julia> (nv(g), ne(g))
(3, 0)
```
"""
function edgeless_graph(graph::AbstractNamedGraph)
    return rem_edges(graph, edges(graph))
end

"""
    directed_graph(graph::AbstractNamedGraph)

A directed version of `graph`, with each undirected edge replaced by a pair of
edges pointing in both directions. An already directed `graph` is returned as-is.

See also [`undirected_graph`](@ref).

# Examples

```jldoctest
julia> using Graphs: ne

julia> using NamedGraphs: directed_graph, named_path_graph, undirected_graph

julia> g = named_path_graph(3);

julia> ne(directed_graph(g))
4

julia> ne(undirected_graph(directed_graph(g)))
2
```
"""
directed_graph(graph::AbstractNamedGraph) = directed_namedgraph(graph)

"""
    undirected_graph(graph::AbstractNamedGraph)

An undirected version of `graph`, with each directed edge replaced by an
undirected one and a pair of opposite edges collapsing into a single edge. An
already undirected `graph` is returned as-is.

See also [`directed_graph`](@ref).
"""
undirected_graph(graph::AbstractNamedGraph) = undirected_namedgraph(graph)

# The trait dispatch happens in these hooks so that the two documented methods
# above are plain ones, like `similar_namedgraph` in `similar_graph.jl`.
@traitfn directed_namedgraph(graph::AbstractNamedGraph::IsDirected) = graph
@traitfn undirected_namedgraph(graph::AbstractNamedGraph::(!IsDirected)) = graph

@traitfn function directed_namedgraph(graph::AbstractNamedGraph::(!IsDirected))
    digraph = similar_graph(directed_graph_type(graph), vertices(graph))
    add_edges!(digraph, all_edges(graph))
    return digraph
end

@traitfn function undirected_namedgraph(graph::AbstractNamedGraph::IsDirected)
    undigraph = similar_graph(undirected_graph_type(graph), vertices(graph))
    for e in edges(graph)
        has_edge(undigraph, e) && continue
        add_edge!(undigraph, e)
    end
    return undigraph
end

function Graphs.has_edge(graph::AbstractNamedGraph, edge::AbstractNamedEdge)
    s = get_encoded_vertex(graph, src(edge), nothing)
    isnothing(s) && return false
    d = get_encoded_vertex(graph, dst(edge), nothing)
    isnothing(d) && return false
    return has_edge(encoded_graph(graph), s, d)
end

# handles two-argument edge constructors like src,dst
Graphs.has_edge(g::AbstractNamedGraph, edge) = has_edge(g, edgetype(g)(edge))
Graphs.has_edge(g::AbstractNamedGraph, src, dst) = has_edge(g, edgetype(g)(src, dst))

function has_path_namedgraph(
        graph::AbstractNamedGraph,
        source,
        destination,
        exclude_vertices
    )
    return has_path(
        encoded_graph(graph),
        encoded_vertex(graph, source),
        encoded_vertex(graph, destination);
        exclude_vertices = map(v -> encoded_vertex(graph, v), exclude_vertices)
    )
end

function Graphs.has_path(
        graph::AbstractNamedGraph, source, destination; exclude_vertices = vertextype(graph)[]
    )
    return has_path_namedgraph(graph, source, destination, exclude_vertices)
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it.
function Graphs.has_path(
        graph::AbstractNamedGraph,
        source::Integer,
        destination::Integer;
        exclude_vertices = vertextype(graph)[]
    )
    return has_path_namedgraph(graph, source, destination, exclude_vertices)
end

function Base.union!(graph1::AbstractNamedGraph, graph2::AbstractNamedGraph)
    for v in vertices(graph2)
        add_vertex!(graph1, v)
    end
    for e in edges(graph2)
        add_edge!(graph1, e)
    end
    return graph1
end

function Base.union(graph1::AbstractNamedGraph, graph2::AbstractNamedGraph)
    V = promote_type(vertextype(graph1), vertextype(graph2))
    # `convert_vertextype` returns `graph1` itself when the type already matches.
    union_graph =
        V == vertextype(graph1) ? similar_graph(graph1) : convert_vertextype(V, graph1)
    return union!(union_graph, graph2)
end

function Base.union(
        graph1::AbstractNamedGraph,
        graph2::AbstractNamedGraph,
        graph3::AbstractNamedGraph,
        graph_rest::AbstractNamedGraph...
    )
    return union(union(graph1, graph2), graph3, graph_rest...)
end

function Graphs.is_directed(graph_type::Type{<:AbstractNamedGraph})
    return is_directed(encoded_graph_type(graph_type))
end

Graphs.is_directed(graph::AbstractNamedGraph) = is_directed(encoded_graph(graph))

Graphs.is_connected(graph::AbstractNamedGraph) = is_connected(encoded_graph(graph))

Graphs.is_cyclic(graph::AbstractNamedGraph) = is_cyclic(encoded_graph(graph))

function Base.reverse(graph::AbstractNamedGraph)
    new_vertices = map(c -> decoded_vertex(graph, c), vertices(encoded_graph(graph)))
    return namedgraph(reverse(encoded_graph(graph)), new_vertices)
end

function Base.reverse!(graph::AbstractNamedGraph)
    reverse!(encoded_graph(graph))
    return graph
end

function Graphs.blockdiag(graph1::AbstractNamedGraph, graph2::AbstractNamedGraph)
    new_encoded_graph = blockdiag(encoded_graph(graph1), encoded_graph(graph2))
    new_vertices = vcat(
        map(c -> decoded_vertex(graph1, c), vertices(encoded_graph(graph1))),
        map(c -> decoded_vertex(graph2, c), vertices(encoded_graph(graph2)))
    )
    @assert allunique(new_vertices)
    return namedgraph(new_encoded_graph, new_vertices)
end

Graphs.nv(graph::AbstractNamedGraph) = nv(encoded_graph(graph))
Graphs.ne(graph::AbstractNamedGraph) = ne(encoded_graph(graph))
function Graphs.adjacency_matrix(graph::AbstractNamedGraph)
    return adjacency_matrix(encoded_graph(graph))
end

function Graphs.connected_components(graph::AbstractNamedGraph)
    encoded_connected_components = connected_components_codes(encoded_graph(graph))
    return map(encoded_connected_components) do encoded_connected_component
        return map(c -> decoded_vertex(graph, c), encoded_connected_component)
    end
end

function boundary_edges(graph::AbstractNamedGraph, subgraph_vertices; dir = :out)
    codes = [encoded_vertex(graph, vertex) for vertex in subgraph_vertices]
    E = edgetype(graph)
    return map(boundary_edges(encoded_graph(graph), codes; dir)) do e
        return E(decoded_vertex(graph, src(e)), decoded_vertex(graph, dst(e)))
    end
end

function Graphs.merge_vertices(
        graph::AbstractNamedGraph, merge_vertices; merged_vertex = first(merge_vertices)
    )
    merged_graph = copy(graph)
    add_vertex!(merged_graph, merged_vertex)
    E = edgetype(graph)
    for vertex in merge_vertices
        for neighbor in outneighbors(graph, vertex)
            neighbor ≠ merged_vertex && add_edge!(merged_graph, E(merged_vertex, neighbor))
        end
        is_directed(graph) || continue
        for neighbor in inneighbors(graph, vertex)
            neighbor ≠ merged_vertex && add_edge!(merged_graph, E(neighbor, merged_vertex))
        end
    end
    for vertex in merge_vertices
        if vertex ≠ merged_vertex
            rem_vertex!(merged_graph, vertex)
        end
    end
    return merged_graph
end

#
# Graph traversals
#

# Overload Graphs.tree. Used for bfs_tree and dfs_tree
# traversal algorithms.
function Graphs.tree(graph::AbstractNamedGraph, parents)
    t = similar_graph(directed_graph(graph), vertices(graph))
    for destination in eachindex(parents)
        source = parents[destination]
        if source != destination
            add_edge!(t, source, destination)
        end
    end
    return t
end

function bfs_tree_namedgraph(graph::AbstractNamedGraph, vertex; kwargs...)
    return Graphs.tree(graph, bfs_parents(graph, vertex; kwargs...))
end
# Disambiguation from Graphs.bfs_tree
function Graphs.bfs_tree(graph::AbstractNamedGraph, vertex::Integer; kwargs...)
    return bfs_tree_namedgraph(graph, vertex; kwargs...)
end
function Graphs.bfs_tree(graph::AbstractNamedGraph, vertex; kwargs...)
    return bfs_tree_namedgraph(graph, vertex; kwargs...)
end

# Returns a Dictionary mapping a vertex to it's parent
# vertex in the traversal/spanning tree.
function bfs_parents_namedgraph(graph::AbstractNamedGraph, vertex; kwargs...)
    encoded_bfs_parents = bfs_parents(
        encoded_graph(graph), encoded_vertex(graph, vertex); kwargs...
    )
    graph_vertices = map(c -> decoded_vertex(graph, c), vertices(encoded_graph(graph)))
    # Unreachable vertices have parent code 0; map them to themselves like
    # `dijkstra_shortest_paths` does.
    parents = map(eachindex(encoded_bfs_parents)) do c
        p = encoded_bfs_parents[c]
        return decoded_vertex(graph, iszero(p) ? c : p)
    end
    return Dictionary(graph_vertices, parents)
end
# Disambiguation from Graphs.jl
function Graphs.bfs_parents(graph::AbstractNamedGraph, vertex::Integer; kwargs...)
    return bfs_parents_namedgraph(graph, vertex; kwargs...)
end
function Graphs.bfs_parents(graph::AbstractNamedGraph, vertex; kwargs...)
    return bfs_parents_namedgraph(graph, vertex; kwargs...)
end

#
# Printing
#

function Base.show(io::IO, mime::MIME"text/plain", graph::AbstractNamedGraph)
    println(io, "$(typeof(graph)) with $(nv(graph)) vertices:")
    show(io, mime, vertices(graph))
    println(io, "\n")
    println(io, "and $(ne(graph)) edge(s):")
    show(io, mime, collect(edges(graph)))
    return nothing
end

Base.show(io::IO, graph::AbstractNamedGraph) = show(io, MIME"text/plain"(), graph)

#
# Convenience functions
#

function Base.:(==)(g1::AbstractNamedGraph, g2::AbstractNamedGraph)
    issetequal(vertices(g1), vertices(g2)) || return false
    for v in vertices(g1)
        issetequal(inneighbors(g1, v), inneighbors(g2, v)) || return false
        issetequal(outneighbors(g1, v), outneighbors(g2, v)) || return false
    end
    return true
end

# Consistent with `==`: commutative sums over the vertices and over the in- and
# out-neighbors of each vertex, so vertex and edge order don't matter. The graph
# type and directedness are left out because `==` can hold across them: an
# undirected edge equals a pair of opposite directed edges. This also covers
# partitioned graphs, whose `==` is stricter than this one.
function Base.hash(graph::AbstractNamedGraph, h::UInt)
    vertices_hash = zero(UInt)
    for v in vertices(graph)
        inneighbors_hash = sum(hash, inneighbors(graph, v); init = zero(UInt))
        outneighbors_hash = sum(hash, outneighbors(graph, v); init = zero(UInt))
        vertices_hash += hash(v, hash(inneighbors_hash, hash(outneighbors_hash)))
    end
    return hash(vertices_hash, hash(:AbstractNamedGraph, h))
end

function Graphs.induced_subgraph(graph::AbstractNamedGraph, subvertices)
    return induced_subgraph_namedgraph(graph, subvertices)
end
# Mirrors the `AbstractGraph` signatures in Graphs.jl so the wrapper above is
# not ambiguous with them.
function Graphs.induced_subgraph(
        graph::AbstractNamedGraph, subvertices::AbstractVector{<:Integer}
    )
    return induced_subgraph_namedgraph(graph, subvertices)
end
function Graphs.induced_subgraph(
        graph::AbstractNamedGraph, edgelist::AbstractVector{<:AbstractEdge}
    )
    return edge_subgraph_namedgraph(graph, to_edges(graph, edgelist)), nothing
end
# Graphs.jl reads a `Vector{Bool}` as a mask over `1:nv(graph)`. That is
# position-dependent, and a named graph does not promise any correspondence
# between a vertex's position and its name, so here it is a list of vertex
# names like any other, which happen to be `Bool`s.
function Graphs.induced_subgraph(
        graph::AbstractNamedGraph, subvertices::AbstractVector{Bool}
    )
    return induced_subgraph_namedgraph(graph, subvertices)
end

function induced_subgraph_namedgraph(graph::AbstractGraph, subvertices)
    return induced_subgraph_from_vertices(graph, to_vertices(graph, subvertices))
end

function induced_subgraph_from_vertices(graph::AbstractGraph, subvertices)
    # `subvertices` is an arbitrary iterable here (`to_vertices` wraps vectors in
    # `Vertices`, which is not an `AbstractArray`), so this avoids `filter` and
    # only builds the list of offenders when there is something to report.
    if any(v -> v ∉ vertices(graph), subvertices)
        unknown_vertices = [v for v in subvertices if v ∉ vertices(graph)]
        throw(
            ArgumentError(
                "Can't take the subgraph induced by vertices that aren't in the graph: $(unknown_vertices)."
            )
        )
    end
    subgraph = similar_graph(graph, subvertices)
    add_edges!(subgraph, subgraph_edges(graph, subvertices))
    return subgraph, nothing
end

function subgraph_edges(graph::AbstractGraph, subvertices)
    subvertices_set = Set(subvertices)
    return Iterators.filter(edges(graph)) do edge
        return src(edge) in subvertices_set && dst(edge) in subvertices_set
    end
end

"""
    all_edges(graph::AbstractNamedGraph)

Both directions of each edge of an undirected `graph`, each edge immediately
followed by its reverse, or just the edges of a directed one. Useful where a
value belongs to a direction rather than to an edge, such as a message on each
directed edge.

# Examples

```jldoctest
julia> using NamedGraphs: all_edges, named_path_digraph, named_path_graph

julia> collect(all_edges(named_path_graph(3)))
4-element Vector{NamedEdge{Int64}}:
 1 => 2
 2 => 1
 2 => 3
 3 => 2

julia> collect(all_edges(named_path_digraph(3)))
2-element Vector{NamedEdge{Int64}}:
 1 => 2
 2 => 3
```
"""
function all_edges end

@traitfn function all_edges(g::AbstractNamedGraph::IsDirected)
    return edges(g)
end

@traitfn function all_edges(g::AbstractNamedGraph::(!IsDirected))
    return NamedAllEdgeIter(g)
end

"""
    edge_subgraph(graph::AbstractNamedGraph, edges)

The subgraph of `graph` spanned by `edges`, holding the vertices those edges touch
and no edges besides `edges` themselves. See also [`subgraph`](@ref), which is
induced by a set of vertices and keeps every edge of `graph` between them.

# Examples

```jldoctest
julia> using Graphs: edges, vertices

julia> using NamedGraphs: edge_subgraph, named_grid

julia> g = edge_subgraph(named_grid((2, 2)), [(1, 1) => (2, 1), (1, 2) => (2, 2)]);

julia> collect(vertices(g))
4-element Vector{Tuple{Int64, Int64}}:
 (1, 1)
 (1, 2)
 (2, 1)
 (2, 2)

julia> collect(edges(g))
2-element Vector{NamedEdge{Tuple{Int64, Int64}}}:
 (1, 1) => (2, 1)
 (1, 2) => (2, 2)
```
"""
function edge_subgraph(graph::AbstractNamedGraph, edges)
    return edge_subgraph_namedgraph(graph, to_edges(graph, edges))
end
function edge_subgraph(
        graph::AbstractNamedGraph,
        edges::Vector{<:AbstractEdge}
    )
    return edge_subgraph_namedgraph(graph, to_edges(graph, edges))
end

function edge_subgraph_namedgraph(graph, edgelist)
    vs = unique(vcat(src.(edgelist), dst.(edgelist)))
    g = subgraph(graph, vs)
    edgeset = Set(edgelist)
    # `collect` since `edges(g)` is a view of `g` and `g` is mutated in the loop.
    for e in collect(edges(g))
        if !(e ∈ edgeset || reverse(e) ∈ edgeset)
            rem_edge!(g, e)
        end
    end
    return g
end
