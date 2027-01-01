# Three-way merge of JSON files. Each value is wrapped as [v], or [] when absent.
# During a rebase or autostash, $b is the local side, so it wins real conflicts.
def opt($k): if type == "object" and has($k) then [.[$k]] else [] end;
def merge($o; $a; $b):
  if $a == $b or $b == $o then $a
  elif $a == $o then $b
  elif $a == [] then $b
  elif $b == [] then $a
  elif ($a[0] | type) == "object" and ($b[0] | type) == "object" then
    [reduce (($a[0] + $b[0]) | keys[]) as $k ({};
      merge($o[0] | opt($k); $a[0] | opt($k); $b[0] | opt($k)) as $v
      | if $v == [] then . else .[$k] = $v[0] end)]
  elif ($a[0] | type) == "array" and ($b[0] | type) == "array" then
    ($o[0] | if type == "array" then . else [] end) as $base
    | [($a[0] - ($base - $b[0])) + ($b[0] - $a[0] - $base)]
  else $b
  end;
merge($o; $a; $b)[0]
