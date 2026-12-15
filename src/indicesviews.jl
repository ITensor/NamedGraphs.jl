using Dictionaries: Dictionaries, AbstractDictionary, AbstractIndices
using Graphs: AbstractEdge, AbstractEdgeIter, AbstractGraph, Edge, edges, edgetype,
    has_edge, has_vertex, is_directed, ne, nv

# Read-only view of the vertices of a graph as a set (an `AbstractIndices`),
# iterating in code order and testing membership through `has_vertex`.
# Default output of `vertices(graph::AbstractNamedGraph)`. Mutable graph types
# with a stored vertex set should return that directly instead so that
# iteration follows insertion order, as `NamedGraph` and `NamedDiGraph` do (for immutable
# graph types like `NamedGridGraph`, code order and insertion order coincide).
# Assumes `has_vertex` is implemented for the wrapped graph (rather than
# falling back to a membership test on `vertices`, which would recurse).
struct NamedVerticesView{V, G <: AbstractGraph{V}} <: AbstractIndices{V}
    graph::G
end

Base.length(vs::NamedVerticesView) = nv(vs.graph)
function Dictionaries.iterate(vs::NamedVerticesView, state...)
    next = iterate(Base.OneTo(nv(vs.graph)), state...)
    isnothing(next) && return nothing
    code, new_state = next
    return decoded_vertex(vs.graph, code), new_state
end
Base.in(vertex::V, vs::NamedVerticesView{V}) where {V} = has_vertex(vs.graph, vertex)

# Token interface, with vertex codes as the tokens.
Dictionaries.istokenizable(vs::NamedVerticesView) = true
Dictionaries.tokentype(vs::NamedVerticesView) = Int
function Dictionaries.iteratetoken(vs::NamedVerticesView, state...)
    return iterate(Base.OneTo(nv(vs.graph)), state...)
end
function Dictionaries.iteratetoken_reverse(vs::NamedVerticesView, state...)
    return iterate(reverse(Base.OneTo(nv(vs.graph))), state...)
end
function Dictionaries.gettoken(vs::NamedVerticesView, vertex)
    has_vertex(vs.graph, vertex) || return (false, 0)
    return (true, encoded_vertex(vs.graph, vertex))
end
Dictionaries.gettokenvalue(vs::NamedVerticesView, token) = decoded_vertex(vs.graph, token)

# Lazy iterator over the edges of a named graph, in the style of
# `Graphs.SimpleGraphs.SimpleEdgeIter`: iterates by decoding the edges of
# `encoded_graph(graph)` and tests membership through `has_edge`.
# Output of `edges(graph::AbstractNamedGraph)`.
struct NamedEdgeIter{V, E <: AbstractNamedEdge{V}, G <: AbstractNamedGraph{V}} <:
    AbstractEdgeIter
    graph::G
end
function NamedEdgeIter(graph::AbstractNamedGraph)
    return NamedEdgeIter{vertextype(graph), edgetype(graph), typeof(graph)}(graph)
end

Base.eltype(::Type{<:NamedEdgeIter{<:Any, E}}) where {E} = E
Base.length(es::NamedEdgeIter) = ne(es.graph)
function Base.iterate(es::NamedEdgeIter, state...)
    next = iterate(edges(encoded_graph(es.graph)), state...)
    isnothing(next) && return nothing
    encoded_edge, new_state = next
    return decoded_edge(es.graph, encoded_edge), new_state
end
Base.in(edge, es::NamedEdgeIter) = has_edge(es.graph, edge)

"""
    edges_equal(edges1, edges2; directed = false)

Whether `edges1` and `edges2` hold the same edges, compared as sets: the order of
the edges and repeated edges don't matter. Either can be the output of
`edges(graph)` or any collection of edges, such as a `Vector` or a `Set`.

On an undirected graph an edge and its reverse are the same edge, so orientation
is ignored. When either argument is `edges(graph)`, whether edges are directed is
taken from `graph` and membership is decided by `has_edge`, matching `in`. When
both are `edges(graph)` of a directed and an undirected graph, they are equal only
if both are empty. When neither comes from a graph, orientation is ignored unless
`directed = true`, and edges are compared with `isequal`.

`==`, `issetequal`, and `issubset` involving `edges(graph)` follow the same rules.

# Examples

```jldoctest
julia> using Graphs: edges

julia> using NamedGraphs: NamedEdge, edges_equal, named_path_digraph, named_path_graph

julia> edges_equal(edges(named_path_graph(3)), [NamedEdge(2 => 1), NamedEdge(2 => 3)])
true

julia> edges_equal(edges(named_path_digraph(3)), [NamedEdge(2 => 1), NamedEdge(2 => 3)])
false

julia> edges_equal([1 => 2, 2 => 3], [3 => 2, 1 => 2, 2 => 1])
true

julia> edges_equal([1 => 2, 2 => 3], [3 => 2, 1 => 2]; directed = true)
false
```
"""
function edges_equal(es1::NamedEdgeIter, es2::NamedEdgeIter)
    return length(es1) == length(es2) && edges_issubset(es1, es2)
end
function edges_equal(es1::NamedEdgeIter, edges2)
    return edges_issubset(edges2, es1) && edges_issubset(es1, edges2)
end
edges_equal(edges1, es2::NamedEdgeIter) = edges_equal(es2, edges1)
function edges_equal(edges1, edges2; directed = false)
    return edges_issubset(edges1, edges2; directed) &&
        edges_issubset(edges2, edges1; directed)
end

# Whether every edge of `edges1` is in `edges2`, with the rules of `edges_equal`.
# Codes are not comparable across graphs, so two edge iterators are compared
# through their named edges rather than their encoded graphs.
function edges_issubset(es1::NamedEdgeIter, es2::NamedEdgeIter)
    is_directed(es1.graph) == is_directed(es2.graph) || return isempty(es1)
    return all(in(es2), es1)
end
edges_issubset(edges1, es2::NamedEdgeIter) = all(in(es2), edges1)
function edges_issubset(es1::NamedEdgeIter, edges2)
    # Keeping only members of `es1` makes the conversion to its edge type safe.
    edges2_set = Set(eltype(es1)(e) for e in edges2 if e in es1)
    directed = is_directed(es1.graph)
    return all(e -> e in edges2_set || (!directed && reverse(e) in edges2_set), es1)
end
function edges_issubset(edges1, edges2; directed = false)
    edges2_set = Set(edges2)
    return all(e -> e in edges2_set || (!directed && reverse(e) in edges2_set), edges1)
end

Base.:(==)(es1::NamedEdgeIter, es2::NamedEdgeIter) = edges_equal(es1, es2)
Base.issetequal(es1::NamedEdgeIter, es2::NamedEdgeIter) = edges_equal(es1, es2)
Base.issubset(es1::NamedEdgeIter, es2::NamedEdgeIter) = edges_issubset(es1, es2)
for T in (:AbstractVector, :AbstractSet, :AbstractIndices)
    @eval begin
        Base.:(==)(es1::NamedEdgeIter, edges2::$T) = edges_equal(es1, edges2)
        Base.:(==)(edges1::$T, es2::NamedEdgeIter) = edges_equal(edges1, es2)
    end
end
# The `AbstractSet` methods resolve ambiguities with Base's `issetequal` methods.
for T in (:Any, :AbstractSet)
    @eval begin
        Base.issetequal(es1::NamedEdgeIter, edges2::$T) = edges_equal(es1, edges2)
        Base.issetequal(edges1::$T, es2::NamedEdgeIter) = edges_equal(edges1, es2)
    end
end
Base.issubset(es1::NamedEdgeIter, edges2) = edges_issubset(es1, edges2)
Base.issubset(edges1, es2::NamedEdgeIter) = edges_issubset(edges1, es2)
Base.show(io::IO, es::NamedEdgeIter) = show(io, collect(es))

# Lazy iterator over both directions of each edge of an undirected named graph.
# Output of `all_edges(graph)` there. Built as an iterator rather than a
# `Iterators.flatten` so that `eltype` and `length` survive: flattening drops
# both, which breaks callers that dispatch on the element type.
struct NamedAllEdgeIter{V, E <: AbstractNamedEdge{V}, G <: AbstractNamedGraph{V}} <:
    AbstractEdgeIter
    graph::G
end
function NamedAllEdgeIter(graph::AbstractNamedGraph)
    return NamedAllEdgeIter{vertextype(graph), edgetype(graph), typeof(graph)}(graph)
end

Base.eltype(::Type{<:NamedAllEdgeIter{<:Any, E}}) where {E} = E
Base.length(es::NamedAllEdgeIter) = 2 * ne(es.graph)
# The state carries the reversed edge still owed for the current forward edge,
# so each edge is emitted immediately before its reverse.
function Base.iterate(es::NamedAllEdgeIter)
    next = iterate(edges(es.graph))
    isnothing(next) && return nothing
    edge, edges_state = next
    return edge, (edges_state, reverse(edge))
end
function Base.iterate(es::NamedAllEdgeIter, state)
    edges_state, owed = state
    isnothing(owed) || return owed, (edges_state, nothing)
    next = iterate(edges(es.graph), edges_state)
    isnothing(next) && return nothing
    edge, new_state = next
    return edge, (new_state, reverse(edge))
end
Base.in(edge, es::NamedAllEdgeIter) = has_edge(es.graph, edge)
Base.show(io::IO, es::NamedAllEdgeIter) = show(io, collect(es))
