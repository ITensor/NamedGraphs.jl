module NamedGraphsDataStructuresExt
using DataStructures: SortedSet
using NamedGraphs: NamedEdgeIter, edges_issubset

# Resolves an ambiguity with DataStructures' `issubset(iterable, ::SortedSet)`.
Base.issubset(es1::NamedEdgeIter, edges2::SortedSet) = edges_issubset(es1, edges2)
end
