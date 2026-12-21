using Graphs: bfs_tree, connected_components, edges, is_tree, ne, nv, rem_vertex!, vertices
using NamedGraphs: BFS, DFS, NamedGraph, RandomBFS, Vertices, all_edges,
    default_root_vertex, directed_graph, eccentricities, forest_cover, named_comb_tree,
    named_grid, named_hexagonal_lattice_graph, named_path_digraph, named_path_graph,
    named_triangular_lattice_graph, spanning_forest, spanning_tree, vertextype
using Test: @test, @testset

gs = [
    ("Chain", named_grid((6, 1))),
    ("Cubic Lattice", named_grid((3, 3, 3))),
    ("Hexagonal Grid", named_hexagonal_lattice_graph(6, 6)),
    ("Comb Tree", named_comb_tree((4, 4))),
    ("Square lattice", named_grid((10, 10))),
    ("Triangular Grid", named_triangular_lattice_graph(5, 5; periodic = true)),
]
algs = (BFS(), DFS(), RandomBFS())

@testset "Test Spanning Trees $g_string, $alg" for (g_string, g) in gs, alg in algs
    s_tree = spanning_tree(g; alg)
    @test is_tree(s_tree)
    @test issetequal(vertices(s_tree), vertices(g))
    @test issubset(all_edges(s_tree), all_edges(g))
end

@testset "Test Forest Cover $g_string" for (g_string, g) in gs
    cover = forest_cover(g)
    cover_edges = mapreduce(forest -> collect(all_edges(forest)), vcat, cover)
    @test issetequal(cover_edges, all_edges(g))
    @test all(issetequal(vertices(forest), vertices(g)) for forest in cover)
    for forest in cover
        trees = NamedGraph[forest[Vertices(vs)] for vs in connected_components(forest)]
        @test all(is_tree.(trees))
    end
end

@testset "default_root_vertex" begin
    @test default_root_vertex(named_path_graph(5)) ∈ (1, 5)
    @test default_root_vertex(named_grid((4, 3))) ∈ ((1, 1), (4, 1), (1, 3), (4, 3))
    t = named_comb_tree((4, 4))
    @test eccentricities(t)[default_root_vertex(t)] == maximum(eccentricities(t))
    @test default_root_vertex(named_path_digraph(5)) == 1
    @test default_root_vertex(bfs_tree(t, (2, 2))) == (2, 2)
    g = directed_graph(named_grid((4, 3)))
    @test default_root_vertex(g) ∈ ((1, 1), (4, 1), (1, 3), (4, 3))
end

@testset "spanning_forest of a disconnected graph" begin
    g = named_grid((4, 4))
    for v in [(2, 1), (2, 2), (2, 3), (2, 4)]
        rem_vertex!(g, v)
    end
    f = spanning_forest(g)
    @test issetequal(vertices(f), vertices(g))
    @test issubset(all_edges(f), all_edges(g))
    @test ne(f) == nv(g) - length(connected_components(g))
    @test all(is_tree(f[Vertices(vs)]) for vs in connected_components(f))
end
