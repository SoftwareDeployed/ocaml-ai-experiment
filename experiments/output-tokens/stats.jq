# Statistics shared by results.sh and invoice-results.sh.
def mean: add / length;
def median: sort | if length % 2 == 1 then .[(length - 1) / 2] else (.[length / 2 - 1] + .[length / 2]) / 2 end;
def r(n): . * n | round / n;
# Two-sided 95% points of the t distribution, by degrees of freedom.
def t95: { "1": 12.7062, "2": 4.3027, "3": 3.1824, "4": 2.7764, "5": 2.5706, "6": 2.4469, "7": 2.3646, "8": 2.306,
           "9": 2.2622, "10": 2.2281, "11": 2.201, "12": 2.1788, "13": 2.1604, "14": 2.1448, "15": 2.1314 }[tostring] // 1.96;
# A list of differences within blocks: their mean and its 95% interval.
def interval:
  length as $n | mean as $m
  | (if $n < 2 then null else ((map(. - $m | . * .) | add) / ($n - 1) | sqrt) end) as $sd
  | { blocks: $n, mean: ($m | r(100)),
      low: (if $sd == null then null else ($m - ($n - 1 | t95) * $sd / ($n | sqrt) | r(100)) end),
      high: (if $sd == null then null else ($m + ($n - 1 | t95) * $sd / ($n | sqrt) | r(100)) end) };
