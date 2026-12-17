class_name ControllerVM
extends RefCounted

## Sandboxed, deterministic JS-like scripting VM for Mode 2 (Controller IDE).
## Features strict per-tick instruction budget (Watchdog Fault), line-accurate
## syntax/runtime error reporting, arrow functions, array helpers, and active PC tracking.

const MAX_OPS_PER_CALL := 3500
const MAX_CONSOLE_LINES := 60

var compile_error: String = ""
var compile_error_line: int = -1
var runtime_error: String = ""
var runtime_error_line: int = -1
var watchdog_fault: bool = false
var last_executed_line: int = -1
var ops_used_last_tick: int = 0
var console_logs: Array[String] = []

var _functions: Dictionary = {} # String -> AST func node
var _top_stmts: Array = []
var _global_env: Dictionary = {}
var _ops_left: int = MAX_OPS_PER_CALL
var _has_return: bool = false
var _return_value: Variant = null

# Lexer/Parser state
var _tokens: Array = []
var _pos: int = 0


func compile(source: String) -> bool:
	compile_error = ""
	compile_error_line = -1
	runtime_error = ""
	runtime_error_line = -1
	watchdog_fault = false
	last_executed_line = -1
	ops_used_last_tick = 0
	console_logs.clear()
	_functions.clear()
	_top_stmts.clear()
	_global_env.clear()

	_tokens = _tokenize(source)
	if not compile_error.is_empty():
		return false
	_pos = 0
	while not _is_eof():
		var stmt: Variant = _parse_statement()
		if not compile_error.is_empty():
			return false
		if stmt != null:
			if stmt["type"] == "func_decl":
				_functions[stmt["name"]] = stmt
			else:
				_top_stmts.append(stmt)

	# Execute top-level declarations (constants, helper vars)
	_ops_left = MAX_OPS_PER_CALL
	var top_env := _make_env({})
	for st in _top_stmts:
		_eval_stmt(st, top_env)
		if not runtime_error.is_empty():
			compile_error = runtime_error
			compile_error_line = runtime_error_line
			return false
	_global_env = top_env["vars"]
	return true


func has_hook(fn_name: String) -> bool:
	return _functions.has(fn_name)


func call_hook(fn_name: String, args: Array) -> Variant:
	if not _functions.has(fn_name) or not compile_error.is_empty() or watchdog_fault:
		return null
	_ops_left = MAX_OPS_PER_CALL
	_has_return = false
	_return_value = null
	var res: Variant = _invoke_user_function(_functions[fn_name], args, _make_env(_global_env))
	ops_used_last_tick += (MAX_OPS_PER_CALL - _ops_left)
	return res


func reset_tick_budget() -> void:
	ops_used_last_tick = 0


func _consume_op(line: int) -> bool:
	_ops_left -= 1
	if line > 0:
		last_executed_line = line
	if _ops_left <= 0:
		watchdog_fault = true
		runtime_error = "Controller Watchdog Fault: exceeded per-tick CPU budget (%d ops)" % MAX_OPS_PER_CALL
		runtime_error_line = line
		return false
	return true


func _fail_compile(msg: String, line: int) -> void:
	if compile_error.is_empty():
		compile_error = "Line %d: %s" % [line, msg]
		compile_error_line = line


func _fail_runtime(msg: String, line: int) -> void:
	if runtime_error.is_empty():
		runtime_error = "Line %d: %s" % [line, msg]
		runtime_error_line = line


# ==============================================================================
# TOKENIZER
# ==============================================================================

func _tokenize(src: String) -> Array:
	var out: Array = []
	var i := 0
	var n := src.length()
	var line := 1

	var keywords := {
		"export": true, "function": true, "let": true, "const": true, "var": true,
		"if": true, "else": true, "for": true, "of": true, "while": true,
		"return": true, "true": true, "false": true, "null": true,
	}

	while i < n:
		var ch := src[i]
		if ch == " " or ch == "\t" or ch == "\r":
			i += 1
			continue
		if ch == "\n":
			line += 1
			i += 1
			continue
		# Line comment
		if ch == "/" and i + 1 < n and src[i + 1] == "/":
			while i < n and src[i] != "\n":
				i += 1
			continue
		# Block comment
		if ch == "/" and i + 1 < n and src[i + 1] == "*":
			i += 2
			while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
				if src[i] == "\n":
					line += 1
				i += 1
			i += 2
			continue
		# String literal
		if ch == "\"" or ch == "'":
			var quote := ch
			i += 1
			var s := ""
			while i < n and src[i] != quote:
				if src[i] == "\\" and i + 1 < n:
					i += 1
					s += src[i]
				else:
					if src[i] == "\n":
						line += 1
					s += src[i]
				i += 1
			if i >= n:
				_fail_compile("Unterminated string literal", line)
				return out
			i += 1
			out.append({"t": "STR", "v": s, "l": line})
			continue
		# Number literal
		if _is_digit(ch) or (ch == "." and i + 1 < n and _is_digit(src[i + 1])):
			var start := i
			var has_dot := false
			while i < n and (_is_digit(src[i]) or (src[i] == "." and not has_dot)):
				if src[i] == ".":
					has_dot = true
				i += 1
			var num_str := src.substr(start, i - start)
			out.append({"t": "NUM", "v": float(num_str), "l": line})
			continue
		# Identifier / Keyword
		if _is_ident_start(ch):
			var start := i
			while i < n and _is_ident_part(src[i]):
				i += 1
			var word := src.substr(start, i - start)
			if keywords.has(word):
				out.append({"t": "KW", "v": word, "l": line})
			else:
				out.append({"t": "ID", "v": word, "l": line})
			continue
		# 3-char operators
		if i + 2 < n:
			var tri := src.substr(i, 3)
			if tri == "===" or tri == "!==":
				out.append({"t": "OP", "v": "==" if tri == "===" else "!=", "l": line})
				i += 3
				continue
		# 2-char operators
		if i + 1 < n:
			var two := src.substr(i, 2)
			if two in ["==", "!=", "<=", ">=", "&&", "||", "+=", "-=", "++", "--", "=>"]:
				out.append({"t": "OP", "v": two, "l": line})
				i += 2
				continue
		# Single-char operators / punctuation
		if ch in ["+", "-", "*", "/", "%", "<", ">", "=", "!", "?", ":"]:
			out.append({"t": "OP", "v": ch, "l": line})
			i += 1
			continue
		if ch in ["(", ")", "{", "}", "[", "]", ",", ".", ";"]:
			out.append({"t": "PUNC", "v": ch, "l": line})
			i += 1
			continue

		_fail_compile("Unexpected character '%s'" % ch, line)
		return out

	out.append({"t": "EOF", "v": "", "l": line})
	return out


func _is_digit(ch: String) -> bool:
	var c := ch.unicode_at(0)
	return c >= 48 and c <= 57


func _is_ident_start(ch: String) -> bool:
	var c := ch.unicode_at(0)
	return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "_" or ch == "$"


func _is_ident_part(ch: String) -> bool:
	return _is_ident_start(ch) or _is_digit(ch)


# ==============================================================================
# PARSER
# ==============================================================================

func _peek(offset: int = 0) -> Dictionary:
	var idx := mini(_pos + offset, _tokens.size() - 1)
	return _tokens[idx]


func _is_eof() -> bool:
	return _peek()["t"] == "EOF"


func _advance() -> Dictionary:
	var tok := _peek()
	if _pos < _tokens.size() - 1:
		_pos += 1
	return tok


func _match_tok(t: String, v: String = "") -> bool:
	var tok := _peek()
	if tok["t"] != t:
		return false
	if not v.is_empty() and tok["v"] != v:
		return false
	_advance()
	return true


func _expect_tok(t: String, v: String = "") -> Dictionary:
	var tok := _peek()
	if tok["t"] != t or (not v.is_empty() and tok["v"] != v):
		_fail_compile("Expected '%s', got '%s'" % [v if not v.is_empty() else t, str(tok["v"])], int(tok["l"]))
		return tok
	return _advance()


func _parse_statement() -> Variant:
	var tok := _peek()
	var line := int(tok["l"])
	if _match_tok("PUNC", ";"):
		return null
	if _match_tok("KW", "export"):
		return _parse_statement()
	if _match_tok("KW", "function"):
		return _parse_func_decl(line)
	if tok["t"] == "KW" and tok["v"] in ["let", "const", "var"]:
		_advance()
		return _parse_var_decl(line)
	if _match_tok("KW", "if"):
		return _parse_if(line)
	if _match_tok("KW", "while"):
		return _parse_while(line)
	if _match_tok("KW", "for"):
		return _parse_for(line)
	if _match_tok("KW", "return"):
		var val: Variant = null
		if not (_peek()["t"] == "PUNC" and _peek()["v"] in [";", "}"]):
			val = _parse_expression()
		_match_tok("PUNC", ";")
		return {"type": "return", "value": val, "line": line}
	if _peek()["t"] == "PUNC" and _peek()["v"] == "{":
		return _parse_block()

	var expr: Variant = _parse_expression()
	_match_tok("PUNC", ";")
	return {"type": "expr_stmt", "expr": expr, "line": line}


func _parse_func_decl(line: int) -> Dictionary:
	var name_tok := _expect_tok("ID")
	_expect_tok("PUNC", "(")
	var params: Array[String] = []
	if not (_peek()["t"] == "PUNC" and _peek()["v"] == ")"):
		while true:
			var p := _expect_tok("ID")
			params.append(str(p["v"]))
			if not _match_tok("PUNC", ","):
				break
	_expect_tok("PUNC", ")")
	var body := _parse_block()
	return {"type": "func_decl", "name": str(name_tok["v"]), "params": params, "body": body, "line": line}


func _parse_var_decl(line: int) -> Dictionary:
	var name_tok := _expect_tok("ID")
	var init_expr: Variant = null
	if _match_tok("OP", "="):
		init_expr = _parse_expression()
	_match_tok("PUNC", ";")
	return {"type": "var_decl", "name": str(name_tok["v"]), "init": init_expr, "line": line}


func _parse_block() -> Dictionary:
	var tok := _expect_tok("PUNC", "{")
	var stmts: Array = []
	while not _is_eof() and not (_peek()["t"] == "PUNC" and _peek()["v"] == "}"):
		var s: Variant = _parse_statement()
		if not compile_error.is_empty():
			return {"type": "block", "stmts": stmts, "line": int(tok["l"])}
		if s != null:
			stmts.append(s)
	_expect_tok("PUNC", "}")
	return {"type": "block", "stmts": stmts, "line": int(tok["l"])}


func _parse_if(line: int) -> Dictionary:
	_expect_tok("PUNC", "(")
	var cond: Variant = _parse_expression()
	_expect_tok("PUNC", ")")
	var then_branch: Variant = _parse_statement()
	var else_branch: Variant = null
	if _match_tok("KW", "else"):
		else_branch = _parse_statement()
	return {"type": "if", "cond": cond, "then": then_branch, "else": else_branch, "line": line}


func _parse_while(line: int) -> Dictionary:
	_expect_tok("PUNC", "(")
	var cond: Variant = _parse_expression()
	_expect_tok("PUNC", ")")
	var body: Variant = _parse_statement()
	return {"type": "while", "cond": cond, "body": body, "line": line}


func _parse_for(line: int) -> Dictionary:
	_expect_tok("PUNC", "(")
	# Check for `for (let x of arr)`
	var saved_pos := _pos
	if _peek()["t"] == "KW" and _peek()["v"] in ["let", "const", "var"]:
		_advance()
	if _peek()["t"] == "ID" and _peek(1)["t"] == "KW" and _peek(1)["v"] == "of":
		var var_name := str(_advance()["v"])
		_advance() # 'of'
		var iterable: Variant = _parse_expression()
		_expect_tok("PUNC", ")")
		var body: Variant = _parse_statement()
		return {"type": "for_of", "var": var_name, "iter": iterable, "body": body, "line": line}
	# Standard C-style for loop
	_pos = saved_pos
	var init_stmt: Variant = null
	if not _match_tok("PUNC", ";"):
		if _peek()["t"] == "KW" and _peek()["v"] in ["let", "const", "var"]:
			_advance()
			init_stmt = _parse_var_decl(line)
		else:
			init_stmt = {"type": "expr_stmt", "expr": _parse_expression(), "line": line}
			_expect_tok("PUNC", ";")
	var cond: Variant = null
	if not (_peek()["t"] == "PUNC" and _peek()["v"] == ";"):
		cond = _parse_expression()
	_expect_tok("PUNC", ";")
	var step: Variant = null
	if not (_peek()["t"] == "PUNC" and _peek()["v"] == ")"):
		step = _parse_expression()
	_expect_tok("PUNC", ")")
	var body: Variant = _parse_statement()
	return {"type": "for", "init": init_stmt, "cond": cond, "step": step, "body": body, "line": line}


func _parse_expression() -> Variant:
	return _parse_assignment()


func _parse_assignment() -> Variant:
	# Arrow function detection: `x => ...` or `(a, b) => ...`
	if _is_arrow_func():
		return _parse_arrow_func()

	var left: Variant = _parse_ternary()
	var tok := _peek()
	if tok["t"] == "OP" and tok["v"] in ["=", "+=", "-="]:
		var op := str(_advance()["v"])
		var right: Variant = _parse_assignment()
		return {"type": "assign", "op": op, "left": left, "right": right, "line": int(tok["l"])}
	return left


func _is_arrow_func() -> bool:
	if _peek()["t"] == "ID" and _peek(1)["t"] == "OP" and _peek(1)["v"] == "=>":
		return true
	if _peek()["t"] == "PUNC" and _peek()["v"] == "(":
		var scan := 1
		while true:
			var t := _peek(scan)
			if t["t"] == "EOF":
				return false
			if t["t"] == "PUNC" and t["v"] == ")":
				return _peek(scan + 1)["t"] == "OP" and _peek(scan + 1)["v"] == "=>"
			if t["t"] == "ID" or (t["t"] == "PUNC" and t["v"] == ","):
				scan += 1
			else:
				return false
	return false


func _parse_arrow_func() -> Dictionary:
	var line := int(_peek()["l"])
	var params: Array[String] = []
	if _peek()["t"] == "ID":
		params.append(str(_advance()["v"]))
	else:
		_expect_tok("PUNC", "(")
		if not (_peek()["t"] == "PUNC" and _peek()["v"] == ")"):
			while true:
				params.append(str(_expect_tok("ID")["v"]))
				if not _match_tok("PUNC", ","):
					break
		_expect_tok("PUNC", ")")
	_expect_tok("OP", "=>")
	var body: Variant
	if _peek()["t"] == "PUNC" and _peek()["v"] == "{":
		body = _parse_block()
	else:
		var expr: Variant = _parse_assignment()
		body = {"type": "block", "stmts": [{"type": "return", "value": expr, "line": line}], "line": line}
	return {"type": "arrow", "params": params, "body": body, "line": line}


func _parse_ternary() -> Variant:
	var expr: Variant = _parse_or()
	if _match_tok("OP", "?"):
		var line := int(_peek()["l"])
		var t_val: Variant = _parse_assignment()
		_expect_tok("OP", ":")
		var f_val: Variant = _parse_assignment()
		return {"type": "ternary", "cond": expr, "then": t_val, "else": f_val, "line": line}
	return expr


func _parse_or() -> Variant:
	var left: Variant = _parse_and()
	while _match_tok("OP", "||"):
		var right: Variant = _parse_and()
		left = {"type": "bin", "op": "||", "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_and() -> Variant:
	var left: Variant = _parse_equality()
	while _match_tok("OP", "&&"):
		var right: Variant = _parse_equality()
		left = {"type": "bin", "op": "&&", "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_equality() -> Variant:
	var left: Variant = _parse_comparison()
	while _peek()["t"] == "OP" and _peek()["v"] in ["==", "!="]:
		var op := str(_advance()["v"])
		var right: Variant = _parse_comparison()
		left = {"type": "bin", "op": op, "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_comparison() -> Variant:
	var left: Variant = _parse_term()
	while _peek()["t"] == "OP" and _peek()["v"] in ["<", "<=", ">", ">="]:
		var op := str(_advance()["v"])
		var right: Variant = _parse_term()
		left = {"type": "bin", "op": op, "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_term() -> Variant:
	var left: Variant = _parse_factor()
	while _peek()["t"] == "OP" and _peek()["v"] in ["+", "-"]:
		var op := str(_advance()["v"])
		var right: Variant = _parse_factor()
		left = {"type": "bin", "op": op, "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_factor() -> Variant:
	var left: Variant = _parse_unary()
	while _peek()["t"] == "OP" and _peek()["v"] in ["*", "/", "%"]:
		var op := str(_advance()["v"])
		var right: Variant = _parse_unary()
		left = {"type": "bin", "op": op, "left": left, "right": right, "line": int(_peek()["l"])}
	return left


func _parse_unary() -> Variant:
	if _peek()["t"] == "OP" and _peek()["v"] in ["-", "!"]:
		var tok := _advance()
		var operand: Variant = _parse_unary()
		return {"type": "unary", "op": str(tok["v"]), "expr": operand, "line": int(tok["l"])}
	return _parse_postfix()


func _parse_postfix() -> Variant:
	var expr: Variant = _parse_primary()
	while true:
		var tok := _peek()
		if _match_tok("PUNC", "."):
			var prop := _expect_tok("ID")
			expr = {"type": "member", "obj": expr, "prop": str(prop["v"]), "line": int(prop["l"])}
		elif _match_tok("PUNC", "["):
			var idx: Variant = _parse_expression()
			_expect_tok("PUNC", "]")
			expr = {"type": "index", "obj": expr, "idx": idx, "line": int(tok["l"])}
		elif _match_tok("PUNC", "("):
			var args: Array = []
			if not (_peek()["t"] == "PUNC" and _peek()["v"] == ")"):
				while true:
					args.append(_parse_expression())
					if not _match_tok("PUNC", ","):
						break
			_expect_tok("PUNC", ")")
			expr = {"type": "call", "callee": expr, "args": args, "line": int(tok["l"])}
		elif tok["t"] == "OP" and tok["v"] in ["++", "--"]:
			_advance()
			expr = {"type": "post_inc", "op": str(tok["v"]), "target": expr, "line": int(tok["l"])}
		else:
			break
	return expr


func _parse_primary() -> Variant:
	var tok := _peek()
	var line := int(tok["l"])
	if tok["t"] == "NUM":
		_advance()
		return {"type": "lit", "v": tok["v"], "line": line}
	if tok["t"] == "STR":
		_advance()
		return {"type": "lit", "v": tok["v"], "line": line}
	if tok["t"] == "KW":
		if tok["v"] == "true":
			_advance()
			return {"type": "lit", "v": true, "line": line}
		if tok["v"] == "false":
			_advance()
			return {"type": "lit", "v": false, "line": line}
		if tok["v"] == "null":
			_advance()
			return {"type": "lit", "v": null, "line": line}
	if tok["t"] == "ID":
		_advance()
		return {"type": "var", "name": str(tok["v"]), "line": line}
	if _match_tok("PUNC", "("):
		var inner: Variant = _parse_expression()
		_expect_tok("PUNC", ")")
		return inner
	if _match_tok("PUNC", "["):
		var items: Array = []
		if not (_peek()["t"] == "PUNC" and _peek()["v"] == "]"):
			while true:
				items.append(_parse_expression())
				if not _match_tok("PUNC", ","):
					break
		_expect_tok("PUNC", "]")
		return {"type": "array", "items": items, "line": line}
	if _match_tok("PUNC", "{"):
		var pairs: Array = []
		if not (_peek()["t"] == "PUNC" and _peek()["v"] == "}"):
			while true:
				var k_tok := _advance()
				var key := str(k_tok["v"])
				_expect_tok("OP", ":")
				var val: Variant = _parse_expression()
				pairs.append([key, val])
				if not _match_tok("PUNC", ","):
					break
		_expect_tok("PUNC", "}")
		return {"type": "object", "pairs": pairs, "line": line}

	_fail_compile("Unexpected token '%s'" % str(tok["v"]), line)
	_advance()
	return {"type": "lit", "v": null, "line": line}


# ==============================================================================
# EVALUATOR
# ==============================================================================

func _make_env(parent_vars: Dictionary) -> Dictionary:
	return {"vars": {}, "parent": parent_vars}


func _env_get(env: Dictionary, name: String) -> Variant:
	var cur: Variant = env
	while cur is Dictionary and cur.has("vars"):
		var v: Dictionary = cur["vars"]
		if v.has(name):
			return v[name]
		cur = cur.get("parent", null)
	if cur is Dictionary and cur.has(name):
		return cur[name]
	if _global_env.has(name):
		return _global_env[name]
	if _functions.has(name):
		return {"__fn__": _functions[name], "__env__": env}
	if name == "Math":
		return {"__math__": true}
	return null


func _env_set(env: Dictionary, name: String, value: Variant) -> void:
	var cur: Variant = env
	while cur is Dictionary and cur.has("vars"):
		var v: Dictionary = cur["vars"]
		if v.has(name):
			v[name] = value
			return
		cur = cur.get("parent", null)
	if _global_env.has(name):
		_global_env[name] = value
		return
	env["vars"][name] = value


func _eval_stmt(stmt: Variant, env: Dictionary) -> void:
	if stmt == null or not runtime_error.is_empty() or _has_return:
		return
	var line := int(stmt.get("line", -1))
	if not _consume_op(line):
		return

	match stmt["type"]:
		"block":
			var child_env := {"vars": {}, "parent": env}
			for s in stmt["stmts"]:
				_eval_stmt(s, child_env)
				if _has_return or not runtime_error.is_empty():
					return
		"var_decl":
			var val: Variant = _eval_expr(stmt["init"], env) if stmt["init"] != null else null
			env["vars"][stmt["name"]] = val
		"expr_stmt":
			_eval_expr(stmt["expr"], env)
		"return":
			_return_value = _eval_expr(stmt["value"], env) if stmt["value"] != null else null
			_has_return = true
		"if":
			if _is_truthy(_eval_expr(stmt["cond"], env)):
				_eval_stmt(stmt["then"], env)
			elif stmt["else"] != null:
				_eval_stmt(stmt["else"], env)
		"while":
			while _is_truthy(_eval_expr(stmt["cond"], env)):
				if not _consume_op(line):
					return
				_eval_stmt(stmt["body"], env)
				if _has_return or not runtime_error.is_empty():
					return
		"for":
			var loop_env := {"vars": {}, "parent": env}
			if stmt["init"] != null:
				_eval_stmt(stmt["init"], loop_env)
			while stmt["cond"] == null or _is_truthy(_eval_expr(stmt["cond"], loop_env)):
				if not _consume_op(line):
					return
				_eval_stmt(stmt["body"], loop_env)
				if _has_return or not runtime_error.is_empty():
					return
				if stmt["step"] != null:
					_eval_expr(stmt["step"], loop_env)
		"for_of":
			var iterable: Variant = _eval_expr(stmt["iter"], env)
			if iterable is Array:
				for item in iterable:
					if not _consume_op(line):
						return
					var iter_env := {"vars": {stmt["var"]: item}, "parent": env}
					_eval_stmt(stmt["body"], iter_env)
					if _has_return or not runtime_error.is_empty():
						return


func _eval_expr(expr: Variant, env: Dictionary) -> Variant:
	if expr == null or not runtime_error.is_empty():
		return null
	var line := int(expr.get("line", -1))
	if not _consume_op(line):
		return null

	match expr["type"]:
		"lit":
			return expr["v"]
		"var":
			return _env_get(env, str(expr["name"]))
		"array":
			var arr: Array = []
			for it in expr["items"]:
				arr.append(_eval_expr(it, env))
			return arr
		"object":
			var d: Dictionary = {}
			for pair in expr["pairs"]:
				d[pair[0]] = _eval_expr(pair[1], env)
			return d
		"arrow":
			return {"__fn__": expr, "__env__": env}
		"unary":
			var v: Variant = _eval_expr(expr["expr"], env)
			if expr["op"] == "-":
				return -float(v)
			if expr["op"] == "!":
				return not _is_truthy(v)
		"post_inc":
			if expr["target"]["type"] == "var":
				var name := str(expr["target"]["name"])
				var old_v := float(_env_get(env, name))
				_env_set(env, name, old_v + (1.0 if expr["op"] == "++" else -1.0))
				return old_v
			return 0.0
		"assign":
			var rval: Variant = _eval_expr(expr["right"], env)
			var op := str(expr["op"])
			if expr["left"]["type"] == "var":
				var name := str(expr["left"]["name"])
				if op == "=":
					_env_set(env, name, rval)
				elif op == "+=":
					_env_set(env, name, float(_env_get(env, name)) + float(rval))
				elif op == "-=":
					_env_set(env, name, float(_env_get(env, name)) - float(rval))
				return rval
			elif expr["left"]["type"] == "member":
				var obj: Variant = _eval_expr(expr["left"]["obj"], env)
				var prop := str(expr["left"]["prop"])
				if obj is Dictionary:
					obj[prop] = rval
				return rval
			return rval
		"ternary":
			return _eval_expr(expr["then"], env) if _is_truthy(_eval_expr(expr["cond"], env)) else _eval_expr(expr["else"], env)
		"bin":
			var op := str(expr["op"])
			if op == "&&":
				var l: Variant = _eval_expr(expr["left"], env)
				return _eval_expr(expr["right"], env) if _is_truthy(l) else false
			if op == "||":
				var l: Variant = _eval_expr(expr["left"], env)
				return l if _is_truthy(l) else _eval_expr(expr["right"], env)
			var lv: Variant = _eval_expr(expr["left"], env)
			var rv: Variant = _eval_expr(expr["right"], env)
			match op:
				"+":
					if lv is String or rv is String:
						return str(lv) + str(rv)
					return float(lv) + float(rv)
				"-": return float(lv) - float(rv)
				"*": return float(lv) * float(rv)
				"/":
					var denom := float(rv)
					return 0.0 if absf(denom) < 0.000001 else float(lv) / denom
				"%":
					var m := int(rv)
					return 0 if m == 0 else int(lv) % m
				"==": return _loose_eq(lv, rv)
				"!=": return not _loose_eq(lv, rv)
				"<": return float(lv) < float(rv)
				"<=": return float(lv) <= float(rv)
				">": return float(lv) > float(rv)
				">=": return float(lv) >= float(rv)
		"member":
			var obj: Variant = _eval_expr(expr["obj"], env)
			var prop := str(expr["prop"])
			if obj is Array and prop == "length":
				return obj.size()
			if obj is String and prop == "length":
				return obj.length()
			if obj is Dictionary:
				if obj.has(prop):
					return obj[prop]
			return null
		"index":
			var obj: Variant = _eval_expr(expr["obj"], env)
			var idx: Variant = _eval_expr(expr["idx"], env)
			if obj is Array:
				var i := int(idx)
				if i >= 0 and i < obj.size():
					return obj[i]
				return null
			if obj is Dictionary:
				return obj.get(str(idx), null)
			return null
		"call":
			return _eval_call(expr, env, line)
	return null


func _eval_call(expr: Dictionary, env: Dictionary, line: int) -> Variant:
	var eval_args: Array = []
	for a in expr["args"]:
		eval_args.append(_eval_expr(a, env))
		if not runtime_error.is_empty():
			return null

	var callee: Dictionary = expr["callee"]
	# Method call: obj.method(args)
	if callee["type"] == "member":
		var obj: Variant = _eval_expr(callee["obj"], env)
		var method := str(callee["prop"])
		return _invoke_method(obj, method, eval_args, env, line)

	# Direct function call
	if callee["type"] == "var":
		var fname := str(callee["name"])
		match fname:
			"abs": return absf(float(eval_args[0])) if eval_args.size() >= 1 else 0.0
			"min": return minf(float(eval_args[0]), float(eval_args[1])) if eval_args.size() >= 2 else 0.0
			"max": return maxf(float(eval_args[0]), float(eval_args[1])) if eval_args.size() >= 2 else 0.0
			"floor": return floorf(float(eval_args[0])) if eval_args.size() >= 1 else 0.0
			"ceil": return ceilf(float(eval_args[0])) if eval_args.size() >= 1 else 0.0
			"round": return roundf(float(eval_args[0])) if eval_args.size() >= 1 else 0.0
			"log", "print":
				var parts: PackedStringArray = []
				for v in eval_args:
					parts.append(str(v))
				if console_logs.size() < MAX_CONSOLE_LINES:
					console_logs.append(" ".join(parts))
				return null

		var fn_val: Variant = _env_get(env, fname)
		if fn_val is Dictionary and fn_val.has("__fn__"):
			return _invoke_user_function(fn_val["__fn__"], eval_args, fn_val["__env__"])
		_fail_runtime("Unknown function '%s'" % fname, line)
		return null

	var f_expr: Variant = _eval_expr(callee, env)
	if f_expr is Dictionary and f_expr.has("__fn__"):
		return _invoke_user_function(f_expr["__fn__"], eval_args, f_expr["__env__"])
	_fail_runtime("Expression is not callable", line)
	return null


func _invoke_method(obj: Variant, method: String, args: Array, env: Dictionary, line: int) -> Variant:
	if obj is Dictionary and obj.has("__math__"):
		match method:
			"abs": return absf(float(args[0])) if args.size() >= 1 else 0.0
			"min": return minf(float(args[0]), float(args[1])) if args.size() >= 2 else 0.0
			"max": return maxf(float(args[0]), float(args[1])) if args.size() >= 2 else 0.0
			"floor": return floorf(float(args[0])) if args.size() >= 1 else 0.0
			"ceil": return ceilf(float(args[0])) if args.size() >= 1 else 0.0
			"round": return roundf(float(args[0])) if args.size() >= 1 else 0.0
			"sqrt": return sqrt(maxf(0.0, float(args[0]))) if args.size() >= 1 else 0.0
		return 0.0

	if obj is Dictionary and obj.has(method):
		var member_val: Variant = obj[method]
		if member_val is Callable:
			return member_val.callv(args)
		if member_val is Dictionary and member_val.has("__fn__"):
			return _invoke_user_function(member_val["__fn__"], args, member_val["__env__"])

	if obj is Array:
		match method:
			"push":
				for a in args:
					obj.append(a)
				return obj.size()
			"includes":
				return args.size() >= 1 and (args[0] in obj)
			"filter":
				var out: Array = []
				if args.size() >= 1 and args[0] is Dictionary and args[0].has("__fn__"):
					for item in obj:
						if not _consume_op(line):
							return out
						if _is_truthy(_invoke_user_function(args[0]["__fn__"], [item], args[0]["__env__"])):
							out.append(item)
				return out
			"map":
				var out: Array = []
				if args.size() >= 1 and args[0] is Dictionary and args[0].has("__fn__"):
					for item in obj:
						if not _consume_op(line):
							return out
						out.append(_invoke_user_function(args[0]["__fn__"], [item], args[0]["__env__"]))
				return out
			"find":
				if args.size() >= 1 and args[0] is Dictionary and args[0].has("__fn__"):
					for item in obj:
						if not _consume_op(line):
							return null
						if _is_truthy(_invoke_user_function(args[0]["__fn__"], [item], args[0]["__env__"])):
							return item
				return null
			"sort":
				var arr_copy: Array = obj
				if args.size() >= 1 and args[0] is Dictionary and args[0].has("__fn__"):
					var cmp_fn: Dictionary = args[0]
					# Insertion sort deterministic & bounded by _ops_left
					for i in range(1, arr_copy.size()):
						var key: Variant = arr_copy[i]
						var j := i - 1
						while j >= 0:
							if not _consume_op(line):
								return arr_copy
							var c := float(_invoke_user_function(cmp_fn["__fn__"], [arr_copy[j], key], cmp_fn["__env__"]))
							if not runtime_error.is_empty():
								return arr_copy
							if c > 0.0:
								arr_copy[j + 1] = arr_copy[j]
								j -= 1
							else:
								break
						arr_copy[j + 1] = key
				else:
					arr_copy.sort()
				return arr_copy

	_fail_runtime("Cannot call method '%s' on %s" % [method, type_string(typeof(obj))], line)
	return null


func _invoke_user_function(fn_node: Dictionary, args: Array, parent_env: Dictionary) -> Variant:
	var call_env := {"vars": {}, "parent": parent_env}
	var params: Array = fn_node["params"]
	for i in range(params.size()):
		call_env["vars"][params[i]] = args[i] if i < args.size() else null

	var prev_has_ret := _has_return
	var prev_ret_val: Variant = _return_value
	_has_return = false
	_return_value = null

	_eval_stmt(fn_node["body"], call_env)
	var result: Variant = _return_value

	_has_return = prev_has_ret
	_return_value = prev_ret_val
	return result


func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int:
		return v != 0
	if v is float:
		return absf(v) > 0.000001
	if v is String:
		return not v.is_empty()
	return true


func _loose_eq(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.0001
	return a == b
