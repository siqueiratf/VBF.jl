# Implements Table 1 — 3 CCZ-inequivalent representatives for n=10
# Paper: Yu, Li, Ichanska, Kaleyski (2025)
# Section: 4.1 Algorithm, Table 1
#
# Pseudocode:
#   F1(x) = x^3 = x^{2^1+1}
#   F2(x) = x^9 = x^{2³+1}
#   F3(x) = x^513 + x^192 + x^96 + x^48 + x^33 + x^18 + x^12
#   Verify: is_quadratic_apn(Fi) for i=1,2,3
#   Verify: ortho-derivative spectra are pairwise distinct (CCZ-inequivalence)
#   Verify: an EA map sends F3 to x^3 + Tr(x^9), replayed point by point
# VBF API used: is_quadratic_apn, differential_spectrum, ortho_derivative, conway_polynomial,
#               partition_refinement_equivalence, search_solutions

include(joinpath(@__DIR__, "helpers.jl"))
using VBFSearch.DiscoveryEvidence: GraphWitnesses

const N10 = 10
const MOD10 = conway_polynomial(N10)  # 1135

# Table 1 polynomial exponents (univariate over GF(2^10)).
const TABLE1_EXPONENTS = [
    [3],                                            # x^3 = x^{2^1+2^0} — Gold k=1 as printed in the supplied LaTeX
    [9],                                            # x^9 = x^{2^3+2^0} — Gold k=3
    [513, 192, 96, 48, 33, 18, 12],                 # shorter rep for x^3+Tr(x^9) class
]

const TABLE1_LABELS = [
    "x^3",
    "x^9",
    "x^513+x^192+x^96+x^48+x^33+x^18+x^12",
]

function build_table1_sboxes(modulus::Int = MOD10)
    [polynomial_sbox(N10, exps; modulus = modulus) for exps in TABLE1_EXPONENTS]
end

# The paper presents F3 as a shorter representative of the class of x^3 + Tr(x^9) (Section 4.1).
# Exponents of Tr(x^9) over GF(2^10): the cyclotomic coset of 9 modulo 2^10 - 1.
const TR_X9_EXPS_N10 = unique([mod(9 << k, (1 << N10) - 1) for k in 0:N10-1])

"""
    table1_shorter_representative(; modulus, timeout_seconds) -> NamedTuple

Find an EA map from F3 of Table 1 to x^3 + Tr(x^9) over GF(2^10), and replay it on all 1024
points. `verified` is `missing` if the search stops before it finds a map.
"""
function table1_shorter_representative(; modulus::Int = MOD10, timeout_seconds::Real = 300)
    F3 = build_table1_sboxes(modulus)[3]
    G = polynomial_sbox(N10, vcat([3], TR_X9_EXPS_N10); modulus = modulus)
    outcome = partition_refinement_equivalence(F3, G; relation = :ea, timeout_seconds)
    outcome isa Found || return (; verified = missing, outcome)
    A = only(search_solutions(outcome))
    columns, constant = Int.(A.linear.cols), Int(A.constant)
    verified = GraphWitnesses.verify_ea_witness(Int.(F3.lut), Int.(G.lut), columns, constant)
    (; verified, outcome, columns, constant)
end

function table1_report(io::IO = stdout)
    print_section(io, "Table 1: 3 CCZ-inequivalent representatives for n=10")

    mod = MOD10
    boxes = build_table1_sboxes(mod)

    # Verify APN
    for (i, (F, lbl)) in enumerate(zip(boxes, TABLE1_LABELS))
        ok = is_quadratic_apn(F)
        print_check(io, "F$i = $lbl is APN over GF(2^10)", ok)
    end

    # Verify pairwise CCZ-inequivalence via ortho-derivative differential spectra
    spectra = [differential_spectrum(ortho_derivative(F)) for F in boxes]
    for i in 1:3, j in (i+1):3
        neq = spectra[i] != spectra[j]
        print_check(io, "F$i and F$j have distinct ortho-derivative spectra (CCZ-inequivalent)", neq)
    end

    r = table1_shorter_representative(; modulus = mod)
    print_check(io, "F3 is EA-equivalent to x^3+Tr(x^9): EA map replayed on all 1024 points", r.verified === true)

    print_kv(io, "n", N10)
    print_kv(io, "modulus (Conway x^10+x^6+x^5+x^3+x^2+x+1)", mod)
    print_kv(io, "completeness",
             "exact APN check; CCZ-inequivalence via ortho-derivative (sufficient but not necessary)")
end

if abspath(PROGRAM_FILE) == @__FILE__
    table1_report()
end
