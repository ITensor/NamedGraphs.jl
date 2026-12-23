using Graphs: Graphs, IsDirected, edges, is_tree, nv, steiner_tree, weights
using SimpleTraits: SimpleTraits, @traitfn, Not

function encoded_steiner_tree_edges(graph, terminals, distmx)
    return edges(steiner_tree(graph, terminals, distmx))
end
function encoded_steiner_tree_edges(graph, terminals, ::Graphs.DefaultDistance)
    return unweighted_steiner_tree_edges(graph, terminals)
end

function steiner_tree_namedgraph(
        g::AbstractNamedGraph, term_vert, distmx = weights(g)
    )
    encoded_tree_edges = encoded_steiner_tree_edges(
        encoded_graph(g),
        map(v -> encoded_vertex(g, v), term_vert),
        encode_dist_matrix(g, distmx)
    )

    featured_vertices = Set{vertextype(g)}()

    tree_edges = edgetype(g)[]

    # Get only those vertices that appear in an edge
    for edge in encoded_tree_edges
        tree_edge = decoded_edge(g, edge)
        push!(tree_edges, tree_edge)
        push!(featured_vertices, src(tree_edge))
        push!(featured_vertices, dst(tree_edge))
    end

    tree = NamedGraph(featured_vertices)
    add_edges!(tree, tree_edges)

    return tree
end

@traitfn function Graphs.steiner_tree(
        g::AbstractNamedGraph::(!IsDirected), term_vert, args...
    )
    return steiner_tree_namedgraph(g, term_vert, args...)
end

# Mirrors the `AbstractGraph` signature in Graphs.jl so the wrapper above is
# not ambiguous with it. Graphs.jl bounds this `distmx` as `<:Real`, unlike the
# `<:Number` it uses elsewhere.
@traitfn function Graphs.steiner_tree(
        g::AbstractNamedGraph::(!IsDirected),
        term_vert::Vector{<:Integer},
        distmx::AbstractMatrix{<:Real} = weights(g)
    )
    return steiner_tree_namedgraph(g, term_vert, distmx)
end
