using Test
using Morpheus2027
const M = Morpheus2027

const L = load_lexicon()
const A = Analyzer(L)

forms(lex, q; kw...) = Set(to_unicode(g.form) for g in generate(L, lex, q; profile="attic", kw...))
readings(w; kw...) = Set((a.lemma, t) for a in analyze(A, w; kw...) for t in postags(a))
lemmata(w; kw...) = Set(a.lemma for a in analyze(A, w; kw...))

@testset "Morpheus2027" begin

@testset "orthography" begin
    for (b, u) in (("a)/nqrwpos", "ἄνθρωπος"), ("lo/gw|", "λόγῳ"), ("au)to/s", "αὐτός"),
                   ("*a)/rgos", "Ἄργος"), ("r(h/twr", "ῥήτωρ"), ("proi+/hmi", "προΐημι"), ("tw=n", "τῶν"))
        @test to_unicode(parse_beta(b)) == u
        @test to_beta(parse_unicode(u)) == b
    end
    @test parse_beta("*)/argos") == parse_beta("*a)/rgos")
    @test to_beta(parse_unicode("Ἄργος"); capfirst=true) == "*)/argos"
    @test_throws ArgumentError parse_beta("a?b"; strict=true)
    @test to_unicode(parse_beta("lo/gos"); oxia=true) == "λ\u1f79γος"
    @test to_unicode(parse_beta("i)/dios"); oxia=true) == "ἴδιος"
    @test to_unicode(parse_beta("ti/s"); oxia=true) == "τ\u1f77ς"
    @test parse_unicode("λ\u1f79γος") == parse_unicode("λόγος")
    w = parse_beta("lu_sa^s")
    @test parse_unicode(M.encode(w)) == w
    @test to_beta(w; quantity=true) == "lu_sa^s"
    @test to_unicode(M.normalize_word(parse_unicode("ἄνθρωπός"))) == "ἄνθρωπος"
    @test to_unicode(M.normalize_word(parse_unicode("καὶ"))) == "καί"
    @test M.nsyllables(parse_unicode("παιδεύω")) == 3
    @test M.nsyllables(parse_unicode("προΐημι")) == 4
end

@testset "features and tags" begin
    f = Features("aor ind act 3 sg")
    @test f == Features(tense=:aorist, mood=:indicative, voice=:active, person=3, number=:singular)
    @test Features(feature_string(f)) == f
    @test_throws ArgumentError Features("nonsense")
    @test_throws ArgumentError Features(tense=:active)
    @test length(expand(Features("masc/fem nom/acc/voc pl"))) == 6
    @test M.restrict(Features("fem"), Features("masc nom sg")) === nothing
    @test M.restrict(Features("fem"), Features("masc/fem nom sg")) == Features("fem nom sg")
    @test M.restrict(Features("comp"), Features("masc nom sg")) == Features("masc nom sg comp")
    @test postag(:verb, f) == "v3saia---"
    @test postag(:verb, Features("pres ind mp 1 sg")) == "v1spie---"
    @test postag(:adjective, Features("fem dat pl comp")) == "a-p---fdc"
    @test postag(:pronoun, Features("1 acc sg")) == "p1s----a-"
    @test postag(:particle, Features()) == "g--------"
    @test dialect_string(M.parse_dialects("attic epic")) == "attic epic"
end

@testset "accent" begin
    acc(s, b=0; kw...) = to_unicode(M.accentuate(parse_beta(s), b, M.AccentSpec(; kw...)))
    @test acc("a)nqrwpos") == "ἄνθρωπος"
    @test acc("a)nqrwpou") == "ἀνθρώπου"
    @test acc("a)nqrwpoi") == "ἄνθρωποι"
    @test acc("dwron") == "δῶρον"
    @test acc("dwrwn") == "δώρων"
    @test acc("lu_e") == "λῦε"
    @test acc("bouleusai"; final_short=false) == "βουλεύσαι"
    @test acc("timhs", 3; kind=M.ACC_ENDING) == "τιμῆς"
    @test acc("timhn", 3; kind=M.ACC_ENDING, ultima_circumflex=false) == "τιμήν"
    @test acc("a)phgon"; limit=2) == "ἀπῆγον"
    @test acc("esti"; kind=M.ACC_ENCLITIC) == "εστι"
end

@testset "sound rules" begin
    j(p, w) = to_unicode(M.join_preverb(parse_unicode(p), M.stripaccent(parse_unicode(w))))
    @test j("ἀπό", "ἔχω") == "ἀπεχω"
    @test j("ἀπό", "ἵημι") == "ἀφιημι"
    @test j("ἐκ", "ἔχω") == "ἐξεχω"
    @test j("ἐν", "βάλλω") == "ἐμβαλλω"
    @test j("σύν", "λέγω") == "συλλεγω"
    @test j("περί", "ἔχω") == "περιεχω"
    @test j("πρό", "ἔχω") == "προεχω"
    aug(s) = [to_unicode(v.form) for v in M.augment(L, parse_unicode(s), UInt32(0), UInt8(0))]
    @test aug("λυ") == ["ἐλυ"]
    @test "ἠγ" in aug("ἀγ")
    red(s) = [to_unicode(v.form) for v in M.reduplicate(L, parse_unicode(s), UInt32(0), UInt8(0))]
    @test red("λυ") == ["λελυ"]
    @test red("φυ") == ["πεφυ"]
end

@testset "generation" begin
    @test "λύω" in forms("λύω", "pres ind act 1 sg")
    @test "ἔλυσα" in forms("λύω", "aor ind act 1 sg")
    @test "λέλυκα" in forms("λύω", "perf ind act 1 sg")
    @test "ἐλύθην" in forms("λύω", "aor ind pass 1 sg")
    @test "βουλεῦσαι" in forms("βουλεύω", "aor inf act")
    @test "βουλεύσαι" in forms("βουλεύω", "aor opt act 3 sg")
    @test "βούλευσαι" in forms("βουλεύω", "aor imp mid 2 sg")
    @test "ἀνθρώπου" in forms("ἄνθρωπος", "gen sg")
    @test "ἄνθρωποι" in forms("ἄνθρωπος", "nom pl")
    @test "τιμῆς" in forms("τιμή", "gen sg")
    @test "χώρας" in forms("χώρα", "gen sg")
    @test "ποιῶ" in forms("ποιέω", "pres ind act 1 sg")
    @test "ἐποίησα" in forms("ποιέω", "aor ind act 1 sg")
    @test "ἀπέλυσα" in forms("ἀπολύω", "aor ind act 1 sg")
    @test "ἀπῆγον" in forms("ἀπάγω", "impf ind act 1 sg")
    @test !isempty(generate(L, "λύω"; tense=:future))
    @test_throws ArgumentError generate(L, "ξξξ")
end

@testset "round trip" begin
    for lex in ("λύω", "ποιέω", "ἀπολύω", "ἄνθρωπος", "τιμή", "ἀγαθός", "ἄδικος", "πόλις")
        ids = Set(L.lexemes[i].id for i in find_lexemes(L, lex))
        gs = generate(L, lex; profile="attic")
        @test !isempty(gs)
        lost = String[]
        for g in gs[1:max(1, length(gs) ÷ 60):end]
            w = to_unicode(g.form)
            any(a -> a.lexeme_id in ids && M.matches(a.features, g.features), analyze(A, w; profile="attic")) ||
                push!(lost, w)
        end
        @test isempty(lost)
    end
end

@testset "analysis" begin
    @test ("ἄνθρωπος", "n-s---mg-") in readings("ἀνθρώπου")
    @test ("ἄνθρωπος", "n-s---mg-") in readings("a)nqrw/pou")
    @test ("ἄνθρωπος", "n-s---mn-") in readings("ἄνθρωπός")
    @test ("ἄνθρωπος", "n-s---mn-") in readings("Ἄνθρωπος")
    @test ("καί", "c--------") in readings("καὶ")
    @test ("λύω", "v1saia---") in readings("ἔλυσα")
    @test ("ἀπολύω", "v1saia---") in readings("ἀπέλυσα")
    @test ("εἰμί", "v3spia---") in readings("ἐστι")
    @test ("ἐγώ", "p1s---mn-") in readings("ἐγώ")
    @test isempty(analyze(A, "ξξξ"))
    @test isempty(analyze(A, ""))
    @test isempty(analyze(A, "..."))
    as, rej = analyze(A, "ἀνθρωποῦ"; debug=true)
    @test !any(a -> a.lemma == "ἄνθρωπος", as)
    @test any(r -> r.reason == :mismatch, rej)
    @test length(analyze_all(A, ["καί", "λόγος"])) == 2
end

@testset "part of speech" begin
    # Two-termination adjectives are adjectives, whatever marker the source used.
    for w in ("ἄδικος", "αἰτίους", "ἄδικον")
        as = filter(a -> a.class == "os_on", analyze(A, w))
        @test !isempty(as)
        @test all(a -> a.pos == :adjective && all(t -> t[1] == 'a', postags(a)), as)
    end
    @test ("ἄδικος", "a-s---fn-") in readings("ἄδικος")
    @test ("δεινός", "a-p---mnc") in readings("δεινότεροι")
    @test ("καλός", "d--------") in readings("καλῶς")
    @test ("ὁ", "l-s---mn-") in readings("ὁ")
    @test all(a -> a.pos == :adjective, filter(a -> a.lemma in ("ἄλλος", "τοιοῦτος", "τοσοῦτος", "οὐδείς"),
        vcat(analyze(A, "ἄλλος"), analyze(A, "τοιοῦτος"), analyze(A, "τοσοῦτος"), analyze(A, "οὐδείς"))))
    @test all(a -> a.pos == :pronoun, filter(a -> a.lemma == "οὗτος", analyze(A, "οὗτος")))
    @test any(a -> a.lemma == "ἁπλόος" && a.features.degree == M.Features("comp").degree, analyze(A, "ἁπλούστερος"))
    @test any(a -> a.lemma == "βέλτιστος" && a.features.degree == M.Features("superl").degree, analyze(A, "βέλτιστος"))
    ly = filter(a -> a.lemma == "λυτός", analyze(A, "λυτός"))
    @test !isempty(ly) && all(a -> a.pos == :verbal_adjective && "lu/w" in a.verbs && !isempty(a.urns), ly)
end

@testset "surface variants" begin
    @test "οὗτος" in lemmata("ταῦθ’")
    @test "ἀντί" in lemmata("ἀνθ'")
    @test "ἐγώ" in lemmata("κἀγώ")
    @test "ἄλλος" in lemmata("τἆλλα")
    @test "ὅς" in lemmata("αἷσπερ")
    @test "ὅς" in lemmata("ἥπερ")
    @test any(a -> "crasis:καί" in a.trace, analyze(A, "κἀγώ"))
    @test !isempty(analyze(A, "’κεῖνος"))
    @test isempty(analyze(A, "κἀγώ"; profile=Profile(variants=Symbol[])))
    @test !isempty(analyze(A, "κἀγώ"))
end

@testset "profiles" begin
    attic_epic = analyze(A, "ἀνθρώποιο"; profile="attic")
    @test !isempty(attic_epic)
    @test !isempty(analyze(A, "ἀνθρώποιο"; profile="epic"))
    both = analyze(A, "ἀνθρώπους"; profile="attic")
    @test !isempty(both) && (both[1].dialects == 0 || both[1].dialects & M.D_ATTIC != 0)
    @test "ἄνθρωπος" in lemmata("ἀνθρωπος"; profile=Profile(ignore_accents=true))
    @test_throws ErrorException profile("klingon")
    mktempdir() do d
        p = joinpath(d, "mine.toml")
        write(p, "base = \"attic\"\nmode = \"rank\"\nexclude = [\"poetic\"]\n")
        pr = load_profile(p)
        @test pr.name == "mine" && pr.mode == :rank && !pr.unaugmented
    end
end

@testset "output" begin
    as = analyze(A, "ἄδικος")
    rows = dramaturg_rows("ἄδικος", as)
    @test !isempty(rows)
    @test all(r -> length(r) == 6 && r[1] == "ἄδικος" && r[2] == "a)/dikos" && startswith(r[5], "urn:cite2:"), rows)
    io = IOBuffer()
    write_full(io, as)
    t = [split(l, '\t') for l in split(chomp(String(take!(io))), '\n')]
    col = Dict(h => i for (i, h) in enumerate(t[1]))
    @test all(r -> length(r) == length(M.FULL_HEADER), t)
    @test all(r -> startswith(r[col["lexeme_id"]], "L") && r[col["morpheus_lemma"]] != "", t[2:end])
    @test any(r -> startswith(r[col["short_meaning"]], "ἄδικος;"), t[2:end])
    rebuilt = Set(join([r[col[c]] for c in ("token", "beta_form", "dramaturg_lemma", "beta_lemma", "lsj_urn", "postag")], '\t') for r in t[2:end])
    @test all(r -> join(r, '\t') in rebuilt, rows)
    @test M.lemma_forms("ἀντί-βολέω")[2] == "a)nti/-bole/w"
    @test M.surface_forms("a)ll'") == ("ἀλλ’", "a)ll'")
    mktempdir() do d
        p = joinpath(d, "out.tsv")
        r = write_dramaturg(p, A, ["ἄδικος", "ξξξ"])
        @test r.rows == length(readlines(p)) && r.unanalyzed == ["ξξξ"]
    end
end

@testset "identity and aliases" begin
    as = filter(a -> a.key == "le/gw2", analyze(A, "λέγειν"))
    @test !isempty(as) && all(a -> isempty(a.aliases), as)
    verbs = filter(a -> a.key in ("le/gw1", "le/gw2", "le/gw3"), analyze(A, "λέγει"))
    @test !isempty(verbs) && verbs[1].key == "le/gw3"
    @test Set(a.key for a in verbs) == Set(["le/gw1", "le/gw2", "le/gw3"])
    @test all(a -> !isempty(a.urns), verbs)
    @test all(a -> !isempty(first_short_meaning(a)), verbs)
    @test startswith(lowercase(strip(split(first_short_meaning(verbs[1]), ';')[2])), "say")
    @test any(a -> a.key == "le/gw1" && occursin("lay", first_short_meaning(a)), verbs)
    @test any(a -> a.key == "le/gw2" && occursin("say", first_short_meaning(a)), verbs)
    say = findfirst(a -> a.key == "le/gw3", verbs)
    gather = findfirst(a -> a.key == "le/gw2", verbs)
    lay = findfirst(a -> a.key == "le/gw1", verbs)
    @test say < gather < lay
    @test any(a -> "dia/-diaita/w" in a.aliases, analyze(A, "διῃτώμην"))
    @test any(a -> a.key == "e)mpi/ptw" && "e)mpi/tnw" in a.aliases, analyze(A, "ἐμπεσεῖν"))
    a = only(filter(a -> a.key == "a)nti/-bole/w", analyze(A, "ἠντεβόλει")))
    @test !a.attested && occursin('+', a.lexeme_id)
end

@testset "editorial layer" begin
    mktempdir() do d
        write(joinpath(d, "lexemes.tsv"), "id\tlemma\tpos\tkey\tprovisional\tsource\nX1\tβλιτυρός\tnoun\t\t\teditor\n")
        write(joinpath(d, "stems.tsv"), "id\tlexeme\tstem\tclass\taccent\tfeatures\tsource\nXS1\tX1\tβλιτυρ\tos_ou\tending\tmasc\teditor\n")
        write(joinpath(d, "links.tsv"), "lexeme\turn\tmethod\tsource\nX1\turn:test:1\teditor\teditor\n")
        L2 = load_lexicon(; links=nothing, extra=[d])
        a = only(analyze(Analyzer(L2), "βλιτυροῦ"))
        @test a.lexeme_id == "X1" && a.urns == ["urn:test:1"] && a.source == "editor"
        @test a.short_meanings == [""]
    end
end

@testset "importer" begin
    mktempdir() do d
        put(p, s) = (f = joinpath(d, p); mkpath(dirname(f)); write(f, s))
        g = "stemlib/Greek/"
        put(g * "rule_files/stemtypes.table", "os_on 03 adj2\nw_stem 01 pp_pr\nconj 014 indecl\nma_matos 023 noun3\n")
        put(g * "rule_files/derivtypes.table", "reg_conj 01 reg_deriv\n")
        put(g * "rule_files/raw_preverbs.table", "apo  a)po/\nhn  a)na/  prevb_augment\n")
        put(g * "stemsrc/lsj.nom", ":le:a)/dikos\n:no:a)dik os_on\n")
        put(g * "stemsrc/vbs.cmp.ml", "a)po/-lu/w a)polu/w\na)po/-zzz a)pozzz\n")
        put(g * "endtables/ascii/os_on.asc", "<G>os</G> os_on masc/fem nom sg\n<G>ou</G> os_on masc/fem/neut gen sg\n")
        put(g * "endtables/ascii/w_stem.asc", "<G>w</G> w_stem pres ind act 1st sg\n")
        put(g * "derivs/ascii/reg_conj.asc", "*   w_stem reg_conj\nt   os_on reg_conj\n")
        put(g * "steminds/nomind", "a)dik :a)/dikos:os_on\n2kai kai/:kai/:conj\nswmat :sw=ma:ma_matos:neut\nfoo :foo:bogus\n")
        put(g * "steminds/vbind", "3lu :lu/w:reg_conj\n")
        put("src/morphlib/augment.c", "augtable TempAugments[] = {\n\"a)\",\t\"h)\",\t(Dialect)ALL_DIAL,   0,\n};\naugtable SyllAugments[] = {\n};\n")
        put("src/anal/docrasis.c", "crasis_table CrasTab[] = {\n\"o(\",\t\"o(\",\tMASCULINE, NOMINATIVE, SINGULAR,\n};\n")
        put("src/anal/checkcrasis.c", "poss_crasis PossCras[] = {\n\"ka)\",\t\"a)\",\t\"kai/\", (Dialect)0,\n};\n")
        put("lsj.tsv", "urn:test:7\ta)/dikos\tadikos\n")
        out = joinpath(d, "out")
        R = M.Importer.import_morpheus(d, out; classes=["os_on", "w_stem"], lsj_index=joinpath(d, "lsj.tsv"), links_out=joinpath(d, "links"))
        reasons = Set(r[1] for r in R.skipped)
        @test "unknown class" in reasons && "nominal derivation from verb roots" in reasons
        @test "compound whose base verb is absent" in reasons
        @test R.deferred["ma_matos"] == 1
        put("short.tsv", "// comment\nurn:test:7\tἄδικος; unjust\n")
        M.Importer.write_short_defs(joinpath(d, "short.tsv"), joinpath(d, "links", "short_defs.tsv"))
        L2 = load_lexicon(out; links=joinpath(d, "links"))
        A2 = Analyzer(L2)
        a = only(analyze(A2, "ἄδικος"))
        @test a.pos == :adjective && a.key == "a)/dikos" && a.urns == ["urn:test:7"]
        @test a.short_meanings == ["ἄδικος; unjust"]
        @test a.lexeme_id == M.Importer.sid("L", "a)/dikos")
        @test only(analyze(A2, "ἀπολύω")).lemma == "ἀπολύω"
        @test only(analyze(A2, "καί")).pos == :conjunction
        @test only(analyze(A2, "κἄδικος")).lemma == "ἄδικος"
    end
end

@testset "evaluation" begin
    base(f...) = joinpath(M.REPO_ROOT, "baseline", f...)
    fs, B = read_baseline(base("morpheus", "lysias1.txt"))
    C = compare(A, fs, B; details=false)
    @test C.total.base > 1900
    @test C.total.found / C.total.base >= 0.98
    # Guessed compounds are kept and marked, so the extra rate is higher than
    # when they appeared only as a fallback.
    @test C.total.extra / C.total.ours < 0.08
    @test !isempty(read_debug_baseline(base("morpheus", "lysias1-d.txt")))
    @test M.split_form_lemma("a)na/,kata/-lu/w") == ("", "a)na/,kata/-lu/w")
    @test M.split_form_lemma("lo/gos,lo/gos") == ("lo/gos", "lo/gos")

    toks, _ = read_agdt(base("agdt", "tlg0540.tlg001.perseus-grc1.tb.xml"))
    @test length(toks) == 2404
    cands = Dict(f => M.candidates(analyze(A, f)) for f in unique(t.form for t in toks))
    s = score_gold(toks, cands)
    @test s.both / s.n > 0.94
    @test M.tag_covers("v1spie---", "v1spim---")
    @test !M.tag_covers("v1spia---", "v2spia---")

    row = first(r for r in dramaturg_rows("ἄδικος", analyze(A, "ἄδικος")) if r[6] == "a-s---mn-")
    old = copy(row); old[6] = "n-s---mn-"
    none = copy(row); none[5] = "urn:none"; none[6] = "n-s---mn-"
    @test carry_over([row, old, none, vcat(["urn:tok"], old)], A) == ["exact", "mapped", "missing", "mapped"]
    lg = first(dramaturg_rows("λέγειν", analyze(A, "λέγειν")))
    lg[3] *= "2"
    @test carry_over([lg], A) == ["mapped"]
end

end
