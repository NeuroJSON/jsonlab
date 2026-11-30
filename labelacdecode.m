function output = labelacdecode(input, varargin)
%
% output = labelacdecode(input)
%
% Decompress a labelac stream (experimental; see labelacencode): the elements' little-endian bytes
% in their row-major order. ZMat (with labelac) does the work when it is installed; else this
% file's vectorized code (a loop over wavefront planes and groups of rANS lanes).
%
% input:
%      input: the labelac stream (uint8 or char)
%
% output:
%      output: the decoded bytes (uint8 row); typecast them to the array's class
%
% examples:
%      z = labelacencode(uint8([0 0 1 1 1 2]));
%      labelacdecode(z)
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

% ZMat's compiled decoder, when it has labelac
persistent nozmat
if (isempty(nozmat) && exist('zmat', 'file'))
    try
        output = zmat(reshape(uint8(input), 1, []), 0, 'labelac');
        if (~isempty(output) || numel(input) < 8)
            output = reshape(output, 1, []);
            return
        end
    catch
    end
    nozmat = true;
end

M = 65536;
LOW = 65536;
INC = 128;
VOTE = 128;
LIMIT = 65535;

b = reshape(uint8(input), 1, []);
if (isempty(b) || b(1) ~= 1)
    error('labelac: not a version-1 stream');
end
at = 1;
[es, at] = getvarint_(b, at);
[nx, at] = getvarint_(b, at);
[ny, at] = getvarint_(b, at);
[count, at] = getvarint_(b, at);
[K, at] = getvarint_(b, at);
if (~any(es == [1 2 4 8]) || nx == 0 || ny == 0 || (count && mod(count, nx * ny)) || K > 65536 || (count && K == 0))
    error('labelac: a malformed header');
end
if (numel(b) - at < K * es)
    error('labelac: the value table ends early');
end
cls = {'uint8', 'uint16', '', 'uint32', '', '', '', 'uint64'};
values = typecast(b(at + 1:at + K * es), cls{es});
at = at + K * es;
if (count == 0)
    output = zeros(1, 0, 'uint8');
    return
end
if (K == 1)
    output = typecast(repmat(values, 1, count), 'uint8');
    return
end
[N, at] = getvarint_(b, at);
if (N == 0 || N > count || numel(b) - at < 4 * N)
    error('labelac: a malformed lane count');
end
state = double(typecast(b(at + 1:at + 4 * N), 'uint32'))';
at = at + 4 * N;
nw = floor((numel(b) - at) / 2);
words = double(typecast(b(at + 1:at + 2 * nw), 'uint16'))';
wp = 0;

% the geometry: coordinates and the coding order (wavefront planes, increasing index in each)
i = (0:count - 1)';
x = mod(i, nx);
y = mod(floor(i / nx), ny);
z = floor(i / (nx * ny));
t = x + y + z;
[~, order] = sort(t);
bounds = [0; cumsum(accumarray(t + 1, 1))];
clear i t;
hasl = x > 0;
hasu = y > 0;
hasf = z > 0;
clear x y z;

sym = zeros(count, 1);
mkeys = zeros(0, 1);
mrows = zeros(0, 1);
counts = zeros(1024, K);
nrow = 0;
for p = 1:numel(bounds) - 1
    lo = bounds(p);
    hi = bounds(p + 1);
    if (hi <= lo)
        continue
    end
    j = order(lo + 1:hi);
    % the plane's context keys, from the planes before it
    L = zeros(numel(j), 1);
    U = L;
    F = L;
    k = hasl(j);
    L(k) = sym(j(k) - 1);
    k = hasu(j);
    U(k) = sym(j(k) - nx);
    k = hasf(j);
    F(k) = sym(j(k) - nx * ny);
    [uk, ~, inv] = unique((L * K + U) * K + F);
    inv = inv(:);
    [tf, loc] = ismember(uk, mkeys);
    rows = zeros(numel(uk), 1);
    rows(tf) = mrows(loc(tf));
    new = uk(~tf);
    if (~isempty(new))
        newrows = nrow + (1:numel(new))';
        if (newrows(end) > size(counts, 1))
            counts(max(2 * size(counts, 1), newrows(end)), K) = 0;
        end
        counts(newrows, :) = 1;
        for nb = [floor(new / (K * K)), mod(floor(new / K), K), mod(new, K)]
            ix = newrows + nb * size(counts, 1);
            counts(ix) = counts(ix) + VOTE;
        end
        rows(~tf) = newrows;
        nrow = newrows(end);
        [mkeys, o] = sort([mkeys; new]);
        mrows = [mrows; newrows];
        mrows = mrows(o);
    end
    nu = numel(rows);
    cu = counts(rows, :);
    f = 1 + floor(cu * (M - K) ./ repmat(sum(cu, 2), 1, K));
    [~, im] = max(cu, [], 2);
    ix = (1:nu)' + (im - 1) * nu;
    f(ix) = f(ix) + M - sum(f, 2);
    c = cumsum(f, 2) - f;
    % the plane's symbols, N consecutive positions (distinct lanes) at a time
    s = zeros(hi - lo, 1);
    for g = lo:N:hi - 1
        ge = min(g + N, hi);
        lanes = mod(g:ge - 1, N)' + 1;
        xs = state(lanes);
        slot = mod(xs, 65536);
        ci = inv(g - lo + 1:ge - lo);
        sg = sum(bsxfun(@le, c(ci, :), slot), 2) - 1;
        ix = ci + sg * nu;
        fs = f(ix);                     % (a 1 x K table indexed by a column is a row: made columns)
        cs = c(ix);
        xs = fs(:) .* floor(xs / 65536) + slot - cs(:);
        need = find(xs < LOW);
        if (~isempty(need))
            if (wp + numel(need) > nw)
                error('labelac: the data ends early');
            end
            xs(need) = xs(need) * 65536 + words(wp + 1:wp + numel(need));
            wp = wp + numel(need);
        end
        state(lanes) = xs;
        s(g - lo + 1:ge - lo) = sg;
    end
    sym(j) = s;
    % the plane counted; the contexts it touched halved while their totals are too big
    counts(rows, :) = counts(rows, :) + accumarray([inv, s + 1], INC, [nu, K]);
    touched = rows;
    while (~isempty(touched))
        big = touched(sum(counts(touched, :), 2) > LIMIT);
        if (isempty(big))
            break
        end
        counts(big, :) = floor((counts(big, :) + 1) / 2);
        touched = big;
    end
end
output = typecast(reshape(values(sym + 1), 1, []), 'uint8');

%% -------------------------------------------------------------------------
function [v, at] = getvarint_(b, at)
v = 0;
scale = 1;
while (true)
    if (at >= numel(b))
        error('labelac: the header ends early');
    end
    at = at + 1;
    c = double(b(at));
    v = v + mod(c, 128) * scale;
    if (c < 128)
        return
    end
    scale = scale * 128;
end
