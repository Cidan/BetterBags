-- query_spec.lua -- Unit tests for util/query.lua (QueryParser module)

local addon = LibStub("AceAddon-3.0"):GetAddon("BetterBags")
LoadBetterBagsModule("util/query.lua")
local QueryParser = addon:GetModule("QueryParser")

describe("QueryParser", function()

  -- ─── Lexer ──────────────────────────────────────────────────────────────────

  describe("Lexer", function()

    it("tokenizes a simple word", function()
      local tokens = QueryParser:Lexer("sword")
      assert.same({{type = "term", value = "sword"}}, tokens)
    end)

    it("tokenizes multiple words as separate terms", function()
      local tokens = QueryParser:Lexer("sword shield")
      assert.same({
        {type = "term", value = "sword"},
        {type = "term", value = "shield"},
      }, tokens)
    end)

    it("tokenizes double-quoted strings", function()
      local tokens = QueryParser:Lexer('"hello world"')
      assert.same({{type = "term", value = "hello world", quoted = true}}, tokens)
    end)

    it("tokenizes single-quoted strings", function()
      local tokens = QueryParser:Lexer("'hello world'")
      assert.same({{type = "term", value = "hello world", quoted = true}}, tokens)
    end)

    it("handles escaped quotes inside quoted strings", function()
      local tokens = QueryParser:Lexer('"he said \\"hello\\""')
      assert.same({{type = "term", value = 'he said "hello"', quoted = true}}, tokens)
    end)

    it("tokenizes the = operator", function()
      local tokens = QueryParser:Lexer("quality = epic")
      assert.same({
        {type = "term", value = "quality"},
        {type = "operator", value = "="},
        {type = "term", value = "epic"},
      }, tokens)
    end)

    it("tokenizes the != operator", function()
      local tokens = QueryParser:Lexer("type != junk")
      assert.same({
        {type = "term", value = "type"},
        {type = "operator", value = "!="},
        {type = "term", value = "junk"},
      }, tokens)
    end)

    it("tokenizes the <= operator", function()
      local tokens = QueryParser:Lexer("level <= 60")
      assert.same({
        {type = "term", value = "level"},
        {type = "operator", value = "<="},
        {type = "term", value = "60"},
      }, tokens)
    end)

    it("tokenizes the >= operator", function()
      local tokens = QueryParser:Lexer("level >= 10")
      assert.same({
        {type = "term", value = "level"},
        {type = "operator", value = ">="},
        {type = "term", value = "10"},
      }, tokens)
    end)

    it("tokenizes the %= operator", function()
      local tokens = QueryParser:Lexer("name %= sword")
      assert.same({
        {type = "term", value = "name"},
        {type = "operator", value = "%="},
        {type = "term", value = "sword"},
      }, tokens)
    end)

    it("tokenizes single-char operators", function()
      local tokens = QueryParser:Lexer("a < b")
      assert.same({
        {type = "term", value = "a"},
        {type = "operator", value = "<"},
        {type = "term", value = "b"},
      }, tokens)
    end)

    it("tokenizes == and ~=, spaced or not", function()
      assert.same({
        {type = "term", value = "name"},
        {type = "operator", value = "=="},
        {type = "term", value = "sword"},
      }, (QueryParser:Lexer("name == sword")))
      assert.same({
        {type = "term", value = "a"},
        {type = "operator", value = "~="},
        {type = "term", value = "b"},
      }, (QueryParser:Lexer("a~=b")))
    end)

    -- A sign is an operator only on its own, so every hyphenated word works as it did.
    it("tokenizes a lone arithmetic sign as an operator, and keeps signs inside words", function()
      assert.same({
        {type = "term", value = "level"},
        {type = "arith", value = "-"},
        {type = "term", value = "10"},
      }, (QueryParser:Lexer("level - 10")))
      assert.same({{type = "term", value = "100-10"}}, (QueryParser:Lexer("100-10")))
      assert.same({{type = "term", value = "-5"}}, (QueryParser:Lexer("-5")))
      for _, sign in ipairs({ "+", "*", "/", "%" }) do
        assert.same({ type = "arith", value = sign }, QueryParser:Lexer("a " .. sign .. " b")[2], sign)
      end
      assert.same({ type = "operator", value = "%=" }, QueryParser:Lexer("a %= b")[2])
    end)

    it("tokenizes commas between function arguments", function()
      assert.same({
        {type = "term", value = "min"},
        {type = "paren", value = "("},
        {type = "term", value = "a"},
        {type = "comma", value = ","},
        {type = "term", value = "b"},
        {type = "paren", value = ")"},
      }, (QueryParser:Lexer("min(a, b)")))
    end)

    it("tokenizes AND as a logical operator", function()
      local tokens = QueryParser:Lexer("sword AND shield")
      assert.same({
        {type = "term", value = "sword"},
        {type = "logical", value = "AND"},
        {type = "term", value = "shield"},
      }, tokens)
    end)

    it("tokenizes OR as a logical operator", function()
      local tokens = QueryParser:Lexer("sword OR shield")
      assert.same({
        {type = "term", value = "sword"},
        {type = "logical", value = "OR"},
        {type = "term", value = "shield"},
      }, tokens)
    end)

    it("tokenizes NOT as a logical operator", function()
      local tokens = QueryParser:Lexer("NOT sword")
      assert.same({
        {type = "logical", value = "NOT"},
        {type = "term", value = "sword"},
      }, tokens)
    end)

    it("treats logical operators as case-insensitive", function()
      local tokens = QueryParser:Lexer("sword and shield or not axe")
      assert.same({
        {type = "term", value = "sword"},
        {type = "logical", value = "AND"},
        {type = "term", value = "shield"},
        {type = "logical", value = "OR"},
        {type = "logical", value = "NOT"},
        {type = "term", value = "axe"},
      }, tokens)
    end)

    it("tokenizes parentheses", function()
      local tokens = QueryParser:Lexer("(sword)")
      assert.same({
        {type = "paren", value = "("},
        {type = "term", value = "sword"},
        {type = "paren", value = ")"},
      }, tokens)
    end)

    it("handles words with underscores", function()
      local tokens = QueryParser:Lexer("item_level")
      assert.same({{type = "term", value = "item_level"}}, tokens)
    end)

    it("handles words with numbers", function()
      local tokens = QueryParser:Lexer("tier5")
      assert.same({{type = "term", value = "tier5"}}, tokens)
    end)

    it("returns an empty table for empty input", function()
      local tokens = QueryParser:Lexer("")
      assert.same({}, tokens)
    end)

    it("returns an empty table for whitespace-only input", function()
      local tokens = QueryParser:Lexer("   ")
      assert.same({}, tokens)
    end)

    it("tokenizes a complex expression", function()
      local tokens = QueryParser:Lexer("quality >= 4 AND (name %= sword OR name %= shield)")
      assert.same({
        {type = "term", value = "quality"},
        {type = "operator", value = ">="},
        {type = "term", value = "4"},
        {type = "logical", value = "AND"},
        {type = "paren", value = "("},
        {type = "term", value = "name"},
        {type = "operator", value = "%="},
        {type = "term", value = "sword"},
        {type = "logical", value = "OR"},
        {type = "term", value = "name"},
        {type = "operator", value = "%="},
        {type = "term", value = "shield"},
        {type = "paren", value = ")"},
      }, tokens)
    end)
  end)

  -- ─── Parser ─────────────────────────────────────────────────────────────────

  describe("Parser", function()

    -- Helper: lex then parse
    local function parse(input)
      local tokens = QueryParser:Lexer(input)
      return QueryParser:Parser(tokens)
    end

    it("parses a simple term", function()
      local ast = parse("sword")
      assert.same({type = "term", value = "sword"}, ast)
    end)

    it("parses a comparison with =", function()
      local ast = parse("quality = epic")
      assert.same({
        type = "comparison",
        field = "quality",
        operator = "=",
        value = "epic",
      }, ast)
    end)

    it("parses a comparison with >=", function()
      local ast = parse("level >= 60")
      assert.same({
        type = "comparison",
        field = "level",
        operator = ">=",
        value = "60",
      }, ast)
    end)

    it("parses a comparison with <=", function()
      local ast = parse("level <= 20")
      assert.same({
        type = "comparison",
        field = "level",
        operator = "<=",
        value = "20",
      }, ast)
    end)

    it("parses a comparison with !=", function()
      local ast = parse("type != junk")
      assert.same({
        type = "comparison",
        field = "type",
        operator = "!=",
        value = "junk",
      }, ast)
    end)

    it("parses a comparison with %=", function()
      local ast = parse("name %= sword")
      assert.same({
        type = "comparison",
        field = "name",
        operator = "%=",
        value = "sword",
      }, ast)
    end)

    it("parses AND expression", function()
      local ast = parse("sword AND shield")
      assert.same({
        type = "logical",
        operator = "AND",
        left = {type = "term", value = "sword"},
        right = {type = "term", value = "shield"},
      }, ast)
    end)

    it("parses OR expression", function()
      local ast = parse("sword OR shield")
      assert.same({
        type = "logical",
        operator = "OR",
        left = {type = "term", value = "sword"},
        right = {type = "term", value = "shield"},
      }, ast)
    end)

    it("parses NOT expression", function()
      local ast = parse("NOT sword")
      assert.same({
        type = "logical",
        operator = "NOT",
        expression = {type = "term", value = "sword"},
      }, ast)
    end)

    it("parses chained AND as left-associative", function()
      local ast = parse("a AND b AND c")
      assert.same({
        type = "logical",
        operator = "AND",
        left = {
          type = "logical",
          operator = "AND",
          left = {type = "term", value = "a"},
          right = {type = "term", value = "b"},
        },
        right = {type = "term", value = "c"},
      }, ast)
    end)

    it("parses mixed AND then OR as (a AND b) OR c", function()
      local ast = parse("a AND b OR c")
      assert.same({
        type = "logical",
        operator = "OR",
        left = {
          type = "logical",
          operator = "AND",
          left = {type = "term", value = "a"},
          right = {type = "term", value = "b"},
        },
        right = {type = "term", value = "c"},
      }, ast)
    end)

    -- Asked (docs/vendor-compat.md, "Decisions"): AND binds tighter than OR, as in Lua. Queries used
    -- to group left to right, so `a OR b AND c` read as `(a OR b) AND c`.
    it("binds AND tighter than OR, as Lua does", function()
      local function shape(n)
        if n.type == "term" then return n.value end
        if n.type == "comparison" then return n.field .. n.operator .. n.value end
        if n.operator == "NOT" then return "NOT " .. shape(n.expression) end
        return "(" .. shape(n.left) .. " " .. n.operator .. " " .. shape(n.right) .. ")"
      end
      assert.are.equal("(a OR (b AND c))", shape(parse("a OR b AND c")))
      assert.are.equal("((a OR (b AND c)) OR d)", shape(parse("a OR b AND c OR d")))
      assert.are.equal("((a AND b) OR (c AND d))", shape(parse("a AND b OR c AND d")))
      assert.are.equal("(NOT a OR (b AND c))", shape(parse("NOT a OR b AND c")))
      assert.are.equal("(a OR (NOT b AND c))", shape(parse("a OR NOT b AND c")))
      assert.are.equal("((a OR b) OR c)", shape(parse("a OR b OR c")), "OR still groups left to right")
      assert.are.equal("((a OR b) AND c)", shape(parse("(a OR b) AND c")))
      assert.are.equal("(ilvl>5 OR (rarity=4 AND name=x))", shape(parse("ilvl > 5 or rarity = 4 and name = x")))
    end)

    -- Issue #1346: a word that did not continue the expression ended the query, dropping it and every word after it
    -- (`Ruby Ring OR Iron` searched `Ruby`). A condition written right after a whole one is joined to it by AND.
    it("joins conditions written one after another with AND, binding as AND does", function()
      local function shape(n)
        if n.type == "term" then return n.value end
        if n.type == "comparison" then return n.field .. n.operator .. n.value end
        if n.operator == "NOT" then return "NOT " .. shape(n.expression) end
        return "(" .. shape(n.left) .. " " .. n.operator .. " " .. shape(n.right) .. ")"
      end
      assert.are.equal("(Ruby AND Ring)", shape(parse("Ruby Ring")))
      assert.are.equal("((Ruby AND Ring) OR Iron)", shape(parse("Ruby Ring OR Iron")))
      assert.are.equal("(Iron OR (Ruby AND Ring))", shape(parse("Iron OR Ruby Ring")))
      assert.are.equal("((Salt AND Pepper) AND Shank)", shape(parse("Salt and Pepper Shank")))
      assert.are.equal("(Salt AND NOT Pepper)", shape(parse("Salt not Pepper")))
      assert.are.equal("((Ruby AND Ring) AND NOT Iron)", shape(parse("Ruby Ring not Iron")))
      assert.are.equal("((alpha AND beta) AND NOT gamma)", shape(parse("alpha AND beta NOT gamma")))
      assert.are.equal("(name=Ruby AND Ring)", shape(parse("name = Ruby Ring")))
      assert.are.equal("(rarity=epic AND type=armor)", shape(parse("rarity = epic type = armor")))
      assert.are.equal("(NOT a AND b)", shape(parse("NOT a b")), "NOT still binds tightest")
      assert.are.equal("((a AND b) OR c)", shape(parse("(a b) OR c")))
      assert.are.equal("(a AND (b OR c))", shape(parse('"a" (b OR c)')))
      assert.are.equal("(Ruby AND Ring)", shape(parse('Ruby "Ring"')))
      assert.same({ type = "logical", operator = "AND", left = { type = "term", value = "Ruby" },
        right = { type = "term", value = "Ring" } }, parse("Ruby Ring"), "the same node an AND written out makes")
      assert.are.equal("(a OR b)", shape(parse("a OR b) AND c")), "a stray closing parenthesis still ends the query")
    end)

    it("still reads an unquoted word right before a parenthesis as a function's name", function()
      local ok, err = pcall(parse, "sword (a OR b)")
      assert.is_false(ok)
      assert.truthy(tostring(err):find("Unknown function: sword", 1, true))
    end)

    it("parses parenthesized expressions for grouping", function()
      local ast = parse("a AND (b OR c)")
      assert.same({
        type = "logical",
        operator = "AND",
        left = {type = "term", value = "a"},
        right = {
          type = "logical",
          operator = "OR",
          left = {type = "term", value = "b"},
          right = {type = "term", value = "c"},
        },
      }, ast)
    end)

    it("parses NOT with a comparison", function()
      local ast = parse("NOT quality = junk")
      assert.same({
        type = "logical",
        operator = "NOT",
        expression = {
          type = "comparison",
          field = "quality",
          operator = "=",
          value = "junk",
        },
      }, ast)
    end)

    it("parses NOT with parenthesized group", function()
      local ast = parse("NOT (a OR b)")
      assert.same({
        type = "logical",
        operator = "NOT",
        expression = {
          type = "logical",
          operator = "OR",
          left = {type = "term", value = "a"},
          right = {type = "term", value = "b"},
        },
      }, ast)
    end)

    it("parses == and ~= comparisons as plain comparisons", function()
      assert.same({ type = "comparison", field = "name", operator = "==", value = "sword" }, parse("name == sword"))
      assert.same({ type = "comparison", field = "name", operator = "~=", value = "sword" }, parse("name ~= sword"))
    end)

    it("says when a comparison's value was quoted", function()
      assert.same({ type = "comparison", field = "name", operator = "=", value = "level", quoted = true },
        parse('name = "level"'))
    end)

    -- Words stay words: the search decides what a word names (a field, a player value, a number,
    -- money, text), by the field compared with.
    it("parses arithmetic in a comparison, multiplication first", function()
      assert.same({
        type = "compare",
        left = { type = "word", value = "ilvl" },
        operator = "<=",
        right = { type = "arith", operator = "-", left = { type = "word", value = "player.level" },
          right = { type = "word", value = "10" } },
      }, parse("ilvl <= player.level - 10"))
      assert.same({
        type = "arith", operator = "+", left = { type = "word", value = "a" },
        right = { type = "arith", operator = "*", left = { type = "word", value = "b" },
          right = { type = "word", value = "c" } },
      }, parse("a + b * c > 1").left)
      assert.same(parse("price * count > 5g"), parse("(price * count) > 5g"))
      assert.are.equal("arith", parse("price * count > 5g").left.type)
    end)

    it("parses function calls and unary minus", function()
      local ast = parse("maxlevel >= min(player.ilvl * 0.95, player.ilvl - 5)")
      assert.are.equal("call", ast.right.type)
      assert.are.equal("min", ast.right.name)
      assert.are.equal(2, #ast.right.args)
      assert.are.equal("max", parse("level < math.max(1, 2)").right.name, "Vendor's math. spelling")
      assert.same({ type = "neg", expression = { type = "word", value = "level" } }, parse("- level < 0").left)
    end)

    it("keeps a quoted word text, even beside arithmetic", function()
      assert.same({ type = "word", value = "level", quoted = true }, parse('name == "level" + 1').right.left)
    end)

    it("mixes comparisons with arithmetic and logic", function()
      local ast = parse("ilvl < player.level - 5 AND rarity = epic")
      assert.are.equal("AND", ast.operator)
      assert.are.equal("compare", ast.left.type)
      assert.same({ type = "comparison", field = "ilvl", operator = "<", value = "player.level" },
        parse("ilvl < player.level"), "a word compared with a word stays a plain comparison")
      assert.same({ type = "comparison", field = "rarity", operator = "=", value = "epic" }, ast.right)
    end)

    it("keeps a word with a sign inside it one value, as before", function()
      assert.same({ type = "comparison", field = "ilvl", operator = ">", value = "100-10" }, parse("ilvl > 100-10"))
    end)

    it("parses a complex nested expression", function()
      local ast = parse("quality >= 4 AND (name %= sword OR name %= shield)")
      assert.same({
        type = "logical",
        operator = "AND",
        left = {
          type = "comparison",
          field = "quality",
          operator = ">=",
          value = "4",
        },
        right = {
          type = "logical",
          operator = "OR",
          left = {
            type = "comparison",
            field = "name",
            operator = "%=",
            value = "sword",
          },
          right = {
            type = "comparison",
            field = "name",
            operator = "%=",
            value = "shield",
          },
        },
      }, ast)
    end)
  end)

  -- ─── Query (integration) ───────────────────────────────────────────────────

  -- ─── Rewriting rules written before AND bound tighter than OR ─────────────────

  describe("GroupLeftToRight", function()
    -- The parser as it was before AND bound tighter than OR: AND and OR at one precedence, grouped
    -- left to right; a term, `field op value`, `NOT term` or a parenthesized group, the closing
    -- parenthesis optional; whatever follows the first expression ignored.
    local function oldParse(tokens)
      local i = 1
      local function peek() return tokens[i] end
      local expression
      local function term()
        local t = peek()
        if t and t.type == "paren" and t.value == "(" then
          i = i + 1
          local e = expression()
          if peek() and peek().type == "paren" and peek().value == ")" then i = i + 1 end
          return e
        elseif t and t.type == "logical" and t.value == "NOT" then
          i = i + 1
          return { type = "logical", operator = "NOT", expression = term() }
        elseif t and t.type == "term" then
          i = i + 1
          if peek() and peek().type == "operator" then
            local op = peek().value
            i = i + 1
            local v = assert(peek() and peek().type == "term" and peek(), "value")
            i = i + 1
            return { type = "comparison", field = t.value, operator = op, value = v.value }
          end
          return { type = "term", value = t.value }
        end
        error("unexpected")
      end
      expression = function()
        local left = term()
        while peek() and peek().type == "logical" do
          local op = peek().value
          assert(op ~= "NOT", "binary NOT")
          i = i + 1
          left = { type = "logical", operator = op, left = left, right = term() }
        end
        return left
      end
      return expression()
    end

    local function shape(n)
      if n == nil then return "nil" end
      if n.type == "term" then return n.value end
      if n.type == "comparison" then return n.field .. n.operator .. n.value end
      if n.operator == "NOT" then return "NOT " .. shape(n.expression) end
      return "(" .. shape(n.left) .. " " .. n.operator .. " " .. shape(n.right) .. ")"
    end

    local function oldShape(text)
      local ok, ast = pcall(function() return oldParse(QueryParser:Lexer(text)) end)
      return ok and shape(ast) or "invalid"
    end

    it("adds parentheses so a rule keeps the meaning it had", function()
      assert.are.equal("(a OR b) AND c", QueryParser:GroupLeftToRight("a OR b AND c"))
      assert.are.equal("((a OR b) AND c OR d) AND e", QueryParser:GroupLeftToRight("a OR b AND c OR d AND e"))
      assert.are.equal("(a AND b OR c) AND d", QueryParser:GroupLeftToRight("a AND b OR c AND d"))
      assert.are.equal("(a OR b) AND c AND d", QueryParser:GroupLeftToRight("a OR b AND c AND d"), "no more than needed")
      assert.are.equal("x AND ((a OR b) AND c)", QueryParser:GroupLeftToRight("x AND (a OR b AND c)"))
      assert.are.equal("(NOT a or b) and c", QueryParser:GroupLeftToRight("NOT a or b and c"))
      assert.are.equal('(type = armor OR name = "Large Sack") AND ilvl > 200',
        QueryParser:GroupLeftToRight('type = armor OR name = "Large Sack" AND ilvl > 200'), "quotes kept")
      assert.are.equal("(tradeskill OR (a OR b)) AND exp = tww",
        QueryParser:GroupLeftToRight("tradeskill OR (a OR b) AND exp = tww"))
    end)

    it("leaves a rule that does not mix them, or that does not parse, as it is", function()
      for _, q in ipairs({ "a AND b OR c", "a OR b OR c", "a AND b AND c", "(a OR b) AND c", "rarity = epic",
        "exp = mid and not \"housing decor\"", "ilvl < 220 and (armor or weapon)", "", "AND a", "a = ", "a NOT b" }) do
        assert.are.equal(q, QueryParser:GroupLeftToRight(q), q)
      end
    end)

    -- The lexer rejects a control character; a saved rule holding one must not stop the load.
    it("leaves a rule the lexer cannot read as it is, without failing", function()
      local odd = "a OR b\001 AND c"
      assert.are.equal(odd, QueryParser:GroupLeftToRight(odd))
      assert.are.equal("a OR AND b", QueryParser:GroupLeftToRight("a OR AND b"))
    end)

    it("keeps what an unclosed parenthesis or a stray one meant", function()
      assert.are.equal(oldShape("(a OR b AND c"), shape(QueryParser:Query(QueryParser:GroupLeftToRight("(a OR b AND c"))))
      assert.are.equal(oldShape("a OR b) AND c"), shape(QueryParser:Query(QueryParser:GroupLeftToRight("a OR b) AND c"))))
    end)

    -- A thousand random rules, each read as the old parser read it and as the current one reads its
    -- rewrite: the two must be the same expression.
    it("gives every rule the meaning it had, over random rules", function()
      local seed = 1177
      local function random(n)
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed % n + 1
      end
      local atoms = { "a", "b", "c", "ilvl > 5", 'name = "x y"', "rarity = epic", "tradeskill" }
      local ops = { "AND", "OR", "and", "or" }
      local function expr(depth)
        local parts = {}
        for n = 1, random(4) do
          if n > 1 then table.insert(parts, ops[random(#ops)]) end
          local item = atoms[random(#atoms)]
          if depth < 3 and random(4) == 1 then item = "(" .. expr(depth + 1) .. ")" end
          if random(5) == 1 then item = "NOT " .. item end
          table.insert(parts, item)
        end
        return table.concat(parts, " ")
      end
      for _ = 1, 1000 do
        local q = expr(1)
        local rewritten = QueryParser:GroupLeftToRight(q)
        assert.are.equal(oldShape(q), shape(QueryParser:Query(rewritten)), q .. " -> " .. rewritten)
        assert.are.equal(rewritten, QueryParser:GroupLeftToRight(rewritten), "a rewrite needs no other")
      end
    end)
  end)

  describe("Query", function()

    it("returns an AST for a valid simple query", function()
      local ast = QueryParser:Query("sword")
      assert.is_not_nil(ast)
      assert.same({type = "term", value = "sword"}, ast)
    end)

    it("returns an AST for a valid complex query", function()
      local ast = QueryParser:Query("quality >= 4 AND name %= sword")
      assert.is_not_nil(ast)
      assert.are.equal("logical", ast.type)
      assert.are.equal("AND", ast.operator)
    end)

    it("returns nil for malformed input (missing value after operator)", function()
      local ast = QueryParser:Query("quality =")
      assert.is_nil(ast)
    end)

    -- NOT only ever comes before what it negates. Right after a condition it starts the next one, joined by AND
    -- (#1346); it used to make the query invalid, matching nothing.
    it("reads a NOT right after a condition as AND NOT", function()
      assert.same(QueryParser:Query("alpha AND NOT beta"), QueryParser:Query("alpha NOT beta"))
      assert.same(QueryParser:Query("alpha AND beta AND NOT gamma"), QueryParser:Query("alpha AND beta NOT gamma"))
      assert.same(QueryParser:Query("Rings AND NOT Included"), QueryParser:Query("Rings Not Included"))
    end)

    -- The old category editor saved a category's group by as a clause at the end of its rule; DB:NormalizeCategories
    -- moves it to the category at load. Until then the rule's search leaves it out.
    it("leaves a trailing group by clause out of the search", function()
      assert.same(QueryParser:Query("type = armor"), QueryParser:Query("type = armor group by type"))
      assert.same(QueryParser:Query("type = armor"), QueryParser:Query("type = armor GROUP  BY Expansion "))
      assert.same(QueryParser:Query("Ruby AND Ring"), QueryParser:Query("Ruby Ring group by subtype"))
      assert.same(QueryParser:Query("name = regroup AND by AND type"), QueryParser:Query("name = regroup by type"),
        "group inside a word starts no clause")
      assert.same(QueryParser:Query("a AND group AND by AND color"), QueryParser:Query("a group by color"),
        "a word no group by names")
      assert.same(QueryParser:Query("group AND by AND type"), QueryParser:Query("group by type"),
        "a rule that is only the clause is read as its words, so the Search Rule tab accepts it")
      assert.same(QueryParser:Query("group AND by AND type"), QueryParser:Query("  group by type "))
    end)

    it("splits a rule's trailing group by clause from it, saying the group by it names", function()
      assert.same({ "type = armor ", 1 }, { QueryParser:GroupByClause("type = armor group by type") })
      assert.same({ "x ", 2 }, { QueryParser:GroupByClause("x Group By SUBTYPE  ") })
      assert.same({ "", 3 }, { QueryParser:GroupByClause("group by exp") })
      assert.same({ "a\t", 3 }, { QueryParser:GroupByClause("a\tgroup\tby\texpansion") })
      assert.same({ "", 0 }, { QueryParser:GroupByClause("group by none") })
      assert.same({ "name = regroup by type" }, { QueryParser:GroupByClause("name = regroup by type") })
      assert.same({ "a group by color" }, { QueryParser:GroupByClause("a group by color") })
      assert.same({ "a group by type b" }, { QueryParser:GroupByClause("a group by type b") })
    end)

    it("returns nil for arithmetic that is not compared, an unknown function, or a missing side", function()
      assert.is_nil(QueryParser:Query("level + 1"))
      assert.is_nil(QueryParser:Query("foo(1) > 2"))
      assert.is_nil(QueryParser:Query("level > min(1,"))
      assert.is_nil(QueryParser:Query("level >"))
      assert.is_nil(QueryParser:Query("level > 1 +"))
      assert.is_nil(QueryParser:Query("(rarity = epic) + 1 > 2"), "a condition is not a number")
      assert.is_nil(QueryParser:Query("(rarity = epic) > 2"))
      assert.is_nil(QueryParser:Query("2 < (rarity = epic)"))
    end)

    it("returns nil for unexpected tokens", function()
      -- A lone closing paren with nothing before it
      local ast = QueryParser:Query(")")
      assert.is_nil(ast)
    end)

    it("handles quoted strings in queries", function()
      local ast = QueryParser:Query('"Thunderfury, Blessed Blade of the Windseeker"')
      assert.is_not_nil(ast)
      assert.same({
        type = "term",
        value = "Thunderfury, Blessed Blade of the Windseeker",
        quoted = true,
      }, ast)
    end)

    it("handles single-word queries", function()
      local ast = QueryParser:Query("potion")
      assert.is_not_nil(ast)
      assert.are.equal("term", ast.type)
      assert.are.equal("potion", ast.value)
    end)

    it("handles NOT queries", function()
      local ast = QueryParser:Query("NOT junk")
      assert.is_not_nil(ast)
      assert.are.equal("logical", ast.type)
      assert.are.equal("NOT", ast.operator)
      assert.same({type = "term", value = "junk"}, ast.expression)
    end)
  end)

  -- ─── Context (search-completion.md §1) ──────────────────────────────────────
  -- What a query expects at its cursor (the bytes before it, as EditBox:GetCursorPosition counts them), and the
  -- part of the text a suggestion there replaces.

  describe("Context", function()

    local function at(text, cursor)
      return QueryParser:Context(text, cursor or #text)
    end

    it("expects a condition in an empty query, replacing nothing", function()
      assert.same({ expects = "condition", prefix = "", from = 1, to = 0 }, at(""))
    end)

    it("expects a condition while its first word is typed, replacing the whole word", function()
      assert.same({ expects = "condition", prefix = "rar", from = 1, to = 3 }, at("rar"))
      assert.same({ expects = "condition", prefix = "ra", from = 1, to = 6 }, at("rarity", 2),
        "the cursor inside a word: what is before it is typed, the word is replaced")
    end)

    it("says what follows what it replaces", function()
      assert.are.equal("operator", at("ra = epic", 2).after)
      assert.are.equal("term", at("rarity", 0).after)
      assert.is_nil(at("rar").after)
    end)

    it("expects a condition after AND, OR, NOT and an opening parenthesis", function()
      for _, text in ipairs({ "type = armor AND sl", "a OR sl", "NOT sl", "(sl", "a and not (sl" }) do
        local c = at(text)
        assert.are.equal("condition", c.expects, text)
        assert.are.equal("sl", c.prefix, text)
      end
    end)

    it("expects an operator after a word, naming the word", function()
      assert.same({ expects = "operator", prefix = "", from = 8, to = 7, field = "rarity" }, at("rarity "))
      assert.same({ expects = "operator", prefix = ">", from = 8, to = 8, field = "rarity" }, at("rarity >"))
      assert.same({ expects = "operator", prefix = "a", from = 6, to = 6, field = "type" }, at("type a"),
        "a word after a word: an operator, or AND and OR after a plain word")
    end)

    it("expects a value after an operator, naming the field and the operator", function()
      assert.same({ expects = "value", prefix = "", from = 11, to = 10, field = "rarity", operator = ">=", start = 1 },
        at("rarity >= "))
      assert.same({ expects = "value", prefix = "ep", from = 9, to = 10, field = "rarity", operator = ">=", start = 1 },
        at("rarity>=ep"), "unspaced")
      assert.are.equal("operator", at("ilvl >").expects, "right after an operator it may still grow (>=)")
    end)

    it("says where a value's comparison starts: its field's first byte", function()
      assert.are.equal(1, at("rarity >= ").start)
      assert.are.equal(18, at("type = armor AND ilvl > 5").start)
      assert.are.equal(6, at("NOT (ilvl > ").start)
      assert.is_nil(at("ilvl + 5 > ").start, "no one field")
    end)

    it("names no field for a value after an expression, or inside a function's arguments", function()
      local c = at("ilvl + 5 > ")
      assert.are.equal("value", c.expects)
      assert.is_nil(c.field)
      assert.are.equal(">", c.operator)
      assert.is_nil(at("ilvl > player.ilvl - ").field, "the value side already has a part")
      c = at("max(il")
      assert.are.equal("value", c.expects)
      assert.are.equal("il", c.prefix)
      assert.is_nil(c.field)
      assert.are.equal("value", at("level > min(1, ").expects)
      assert.are.equal("none", at("max(ilvl ").expects, "after an argument only a comma, a sign or ) comes")
      -- Found in review: a parenthesis after an operator opens a value worked out, not a condition.
      c = at("ilvl > (le")
      assert.are.equal("value", c.expects)
      assert.is_nil(c.field)
      assert.are.equal("none", at("ilvl > (level ").expects)
      assert.are.equal("join", at("ilvl > (level + 5) ").expects)
    end)

    it("reads a quoted value from after its quote, replacing it quotes and all", function()
      assert.same({ expects = "value", prefix = "Hearth", from = 8, to = 14, quote = '"', field = "name", operator = "=",
        start = 1 }, at('name = "Hearth'))
      local c = at('name = "Hearth" AND x', 11)
      assert.are.equal("Hea", c.prefix)
      assert.same({ 8, 15 }, { c.from, c.to }, "a closed quote is replaced with its closing quote")
      assert.are.equal("logical", c.after)
      c = at("name = 'Hea AND x", 11)
      assert.are.equal("'", c.quote)
      assert.same({ 8, 11 }, { c.from, c.to }, "an unclosed quote reads to the end: only what is before the cursor goes")
    end)

    it("takes a closed quote as finished once the cursor is past it", function()
      local c = at('"a b"')
      assert.are.equal("operator", c.expects)
      assert.is_nil(c.field, "a quoted word is text, never a field")
    end)

    it("expects AND or OR after a whole condition or a group", function()
      assert.same({ expects = "join", prefix = "", from = 14, to = 13 }, at("type = armor "))
      assert.same({ expects = "join", prefix = "a", from = 14, to = 14 }, at("type = armor a"))
      assert.same({ expects = "join", prefix = "AND", from = 7, to = 9 }, at("a = b AND"), "a whole AND being typed")
      assert.are.equal("operator", at("x AND").expects, "after a plain word an operator may come, or AND and OR")
      assert.are.equal("join", at("(a OR b) ").expects)
      assert.are.equal("join", at("ilvl > max(1, 2) ").expects)
    end)

    -- A word, NOT or a group right after a whole condition starts the next condition, joined to it by AND (#1346),
    -- so what follows is read as the parser reads it.
    it("starts a new condition after a whole one, as an AND does", function()
      local c = at("rarity = epic type = ")
      assert.are.equal("value", c.expects)
      assert.are.equal("type", c.field)
      assert.are.equal(15, c.start)
      assert.are.equal("type", at("rarity = epic NOT type = ").field)
      assert.are.equal("rarity", at('name = "x" (rarity = ').field, "a group after a quoted value is no function call")
      assert.same({ expects = "operator", prefix = "", from = 11, to = 10, field = "Ring" }, at("Ruby Ring "))
      assert.are.equal("join", at("Ruby Ring = x ").expects)
      assert.are.equal("join", at("(a b) ").expects, "a group joining two words holds a condition")
      assert.are.equal("none", at("max(ilvl level ").expects, "inside a function's arguments nothing is joined")
    end)

    it("returns nil for a query the lexer cannot read", function()
      assert.is_nil(at("a\1"))
    end)
  end)
end)
