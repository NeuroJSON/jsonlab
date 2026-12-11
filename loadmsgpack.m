function data = loadmsgpack(fname, varargin)
%
% data = loadmsgpack(fname)
%    or
% data = loadmsgpack(fname, 'param1', value1, 'param2', value2, ...)
%
% Parse a MessagePack (https://msgpack.org) file or byte buffer into MATLAB data, as loadbj
% reads the same values from BJData
%
% input:
%      fname: a file name, or the MessagePack bytes (uint8 or char)
%      opt: a struct of options, or ('param', value) pairs:
%           SimplifyCell [1|0]: join lists of numbers into arrays (as loadbj: a list of numbers is
%                         a row, a list of equal-sized lists the rows of a matrix or an N-D
%                         array, numbers of different classes become double)
%           UseMap [0|1]: maps become containers.Map instead of structs
%           JDataDecode [1|0]: decode JData annotations (_ArrayType_, ...) with jdatadecode
%           Backend ['auto'|'mex'|'m']: 'auto' uses the compiled jdai backend (jdai.loadmsgpack)
%                         when it is on the path, else this file's code; 'mex' requires jdai;
%                         'm' never uses it
% output:
%      data: the value; several MessagePack values one after another give a cell of them
%
% Values: nil is [], booleans are logical, integers keep their wire class (a positive fixint
% is uint8, a negative fixint int8, uint16/32/64 and int8/16/32/64 as encoded), float32 is single,
% float64 double, str is char (UTF-8 decoded in MATLAB), bin is a uint8 row, an extension is
% struct('type', int8, 'data', uint8 row), arrays are cells joined as SimplifyCell says (an empty
% array is a 0x1 cell), maps are structs (names through encodevarname; non-string keys as text)
%
% Also read: the typed N-D arrays and containers of unknown length proposed for MessagePack in
% https://github.com/msgpack/msgpack/pull/267 and issue #268:
%      0xc1 [type] [D] [N1 ... ND] [values]: an N-D array of one numeric type (type: 0xca-0xd3;
%                         D: a uint8; Ni: big-endian uint32; the values big-endian, row-major),
%                         given as loadbj gives a typed N-D array (that class, size N1 x ... x ND;
%                         a 1-D array a row)
%      0xc1 0xc3 ... 0xc1 0xc2: an array of unknown length (its values between the two)
%      0xc1 0x01 ... 0xc1 0x00: a map of unknown length (its keys and values between the two)
%
% examples:
%      bytes = savemsgpack('', struct('a', [1 2 3], 'b', 'text'));
%      data = loadmsgpack(bytes)
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

opt = varargin2struct(varargin{:});

% a file:// URL of a local file is that file (file:///C:/... on Windows)
% (no regexp, strtrim or isspace: fname may be binary, and Octave 10's isspace corrupts memory on invalid UTF-8)
lead = find(~ismember(double(fname(1:min(end, 64))), [9:13, 32]), 1);
if (ischar(fname) && length(fname) < 4096 && ~isempty(lead) && strncmpi(fname(lead:end), 'file://', 7))
    localpath = regexprep(fname(lead:end), '^file://(localhost)?', '', 'ignorecase');
    if (~isempty(regexp(localpath, '^/[A-Za-z]:', 'once')))
        localpath = localpath(2:end);
    end
    if (exist(localpath, 'file') == 2)
        fname = localpath;
    end
end

% the compiled backend (jdai) when it is on the path: the same result, much faster; options it does
% not handle, and any error, fall back to the code below
backend = lower(jsonopt('Backend', 'auto', opt));
if (~strcmp(backend, 'm') && exist('jdai_mex', 'file') == 3)
    try
        [data, needdecode] = jdai.loadmsgpack(fname, opt);
        if (needdecode && jsonopt('JDataDecode', 1, opt) == 1)
            data = jdatadecode(data, 'Base64', 0, 'Recursive', 1, varargin{:});
        end
        return
    catch err
        if (strcmp(backend, 'mex'))
            rethrow(err);
        end
    end
end

if (ischar(fname) && length(fname) < 4096 && exist(fname, 'file') == 2)
    fid = fopen(fname, 'rb');
    b = fread(fid, inf, 'uint8=>uint8')';
    fclose(fid);
else
    b = uint8(fname(:)');
end

[data, needdecode] = msgpack_parse(b, jsonopt('SimplifyCell', 1, opt), jsonopt('UseMap', 0, opt));

if (needdecode && jsonopt('JDataDecode', 1, opt) == 1)
    try
        data = jdatadecode(data, 'Base64', 0, 'Recursive', 1, varargin{:});
    catch ME
        warning('Failed to decode embedded JData annotations, return raw data\n\njdatadecode error: %s\n%s\n', ...
                ME.identifier, ME.message);
    end
end

%% =========================================================================
function [data, needdecode] = msgpack_parse(b, simplify, usemap)
% an iterative parser: containers on an explicit stack (no function call per value)

d = double(b);                          % the bytes as numbers (headers, lengths)
len = length(b);
isoct = exist('OCTAVE_VERSION', 'builtin') ~= 0;
if (isoct)
    namepat = '^[A-Za-z_]\w{0,62}$';  % a valid field name (Octave also takes a leading _)
else
    namepat = '^[A-Za-z]\w{0,62}$';
end
[~, ~, endian] = computer;
swap = (endian == 'L');                 % MessagePack is big-endian
needdecode = false;

% the open container (cur: its values, curkeys: a map's keys, curn: how many, curk: how many
% read, curmap: a map, curwant: a map's key comes next, curnest: an array of arrays), and the
% containers around it on a stack
cur = {};
curkeys = {};
curn = 0;
curk = 0;
curmap = false;
curwant = false;
curnest = false;
stk = cell(1, 32);
stkkeys = cell(1, 32);
stkn = zeros(1, 32);
stkk = zeros(1, 32);
stkmap = false(1, 32);
stkwant = false(1, 32);
stknest = false(1, 32);
lv = 0;

roots = {};
pos = 1;

% fixed-size scalars: marker -> class, payload bytes
fixcls = cell(1, 256);
fixlen = zeros(1, 256);
fixcls(203:211 + 1) = {'single', 'double', 'uint8', 'uint16', 'uint32', 'uint64', 'int8', 'int16', 'int32', 'int64'};
fixlen(203:211 + 1) = [4, 8, 1, 2, 4, 8, 1, 2, 4, 8];

try
    while (pos <= len)
        c = d(pos);

        % a map's key that is a short string (the common case): read here
        if (curwant && c >= 160 && c < 192)
            n = c - 160;
            if (isoct || all(d(pos + 1:pos + n) < 128))
                key = char(b(pos + 1:pos + n));
            else
                key = native2unicode(b(pos + 1:pos + n), 'UTF-8');
            end
            if (n > 2 && d(pos + 1) == 95 && d(pos + n) == 95)
                needdecode = true;      % "_..._": a JData annotation, perhaps
            end
            curkeys{curk + 1} = key;
            curwant = false;
            pos = pos + 1 + n;
            continue
        end

        nopen = -1;                     % >= 0: a container of that many values opens (Inf: of unknown length)
        closing = false;                % a container of unknown length ends here

        if (c < 128)                    % positive fixint
            v = b(pos);
            pos = pos + 1;
        elseif (c >= 160 && c < 192)    % fixstr
            n = c - 160;
            if (isoct || all(d(pos + 1:pos + n) < 128))
                v = char(b(pos + 1:pos + n));
            else
                v = native2unicode(b(pos + 1:pos + n), 'UTF-8');
            end
            pos = pos + 1 + n;
        elseif (c >= 224)               % negative fixint
            v = typecast(b(pos), 'int8');
            pos = pos + 1;
        elseif (c < 144)                % fixmap
            nopen = c - 128;
            omap = true;
            pos = pos + 1;
        elseif (c < 160)                % fixarray
            nopen = c - 144;
            omap = false;
            pos = pos + 1;
        elseif (c == 217)               % str8
            n = d(pos + 1);
            if (isoct || all(d(pos + 2:pos + 1 + n) < 128))
                v = char(b(pos + 2:pos + 1 + n));
            else
                v = native2unicode(b(pos + 2:pos + 1 + n), 'UTF-8');
            end
            pos = pos + 2 + n;
        elseif (c >= 202 && c <= 211)   % float32/64, uint8-64, int8-64 (big-endian)
            n = fixlen(c + 1);
            if (swap && n > 1)
                v = typecast(b(pos + n:-1:pos + 1), fixcls{c + 1});
            else
                v = typecast(b(pos + 1:pos + n), fixcls{c + 1});
            end
            pos = pos + 1 + n;
        else
            switch (c)
                case 192                % nil
                    v = [];
                    pos = pos + 1;
                case 194
                    v = false;
                    pos = pos + 1;
                case 195
                    v = true;
                    pos = pos + 1;
                case {196, 197, 198}    % bin8/16/32
                    [n, pos] = mp_len(d, pos, 2 ^ (c - 196));
                    v = b(pos:pos + n - 1);
                    pos = pos + n;
                case {218, 219}         % str16/32
                    [n, pos] = mp_len(d, pos, 2 ^ (c - 217));
                    v = mp_str(b(pos:pos + n - 1), isoct);
                    pos = pos + n;
                case {220, 221}         % array16/32
                    [nopen, pos] = mp_len(d, pos, 2 * (c - 219));
                    omap = false;
                case {222, 223}         % map16/32
                    [nopen, pos] = mp_len(d, pos, 2 * (c - 221));
                    omap = true;
                case {212, 213, 214, 215, 216}  % fixext1/2/4/8/16
                    n = 2 ^ (c - 212);
                    v = struct('type', typecast(b(pos + 1), 'int8'), 'data', b(pos + 2:pos + 1 + n));
                    pos = pos + 2 + n;
                case {199, 200, 201}    % ext8/16/32
                    [n, pos] = mp_len(d, pos, 2 ^ (c - 199));
                    v = struct('type', typecast(b(pos), 'int8'), 'data', b(pos + 1:pos + n));
                    pos = pos + 1 + n;
                case 193                % 0xc1: typed N-D arrays, containers of unknown length
                    t = d(pos + 1);
                    if (t >= 202 && t <= 211)
                        % 0xc1 [type] [D] [N1..ND, big-endian uint32] [values, row-major]
                        nd = d(pos + 2);
                        dims = reshape(d(pos + 3:pos + 2 + 4 * nd), 4, nd)' * [16777216; 65536; 256; 1];
                        n = fixlen(t + 1);
                        count = prod(dims);
                        p0 = pos + 3 + 4 * nd;
                        v = mp_num(b(p0:p0 + count * n - 1), fixcls{t + 1}, swap, n, count);
                        if (nd >= 2)
                            v = permute(reshape(v, fliplr(dims')), nd:-1:1);
                        end
                        pos = p0 + count * n;
                    elseif (t == 195 || t == 1) % 0xc1 0xc3: an array, 0xc1 0x01: a map, of unknown length
                        nopen = Inf;
                        omap = (t == 1);
                        pos = pos + 2;
                    elseif (t == 194 || t == 0) % their ends: 0xc1 0xc2, 0xc1 0x00
                        if (lv == 0 || curn ~= Inf || curmap ~= (t == 0) || (curmap && ~curwant))
                            error('loadmsgpack:format', 'loadmsgpack: an unexpected end of a container (0xc1 0x%02X) at byte %d', t, pos);
                        end
                        closing = true;
                        pos = pos + 2;
                    elseif ((t >= 128 && t < 160) || (t >= 220 && t <= 223))
                        error('loadmsgpack:format', 'loadmsgpack: records with a template (0xc1 0x%02X, at byte %d) are not read', t, pos);
                    else
                        error('loadmsgpack:format', 'loadmsgpack: an unknown typed array (0xc1 0x%02X) at byte %d', t, pos);
                    end
                otherwise
                    error('loadmsgpack:format', 'loadmsgpack: an unknown MessagePack type 0x%02X at byte %d', c, pos);
            end
        end

        if (nopen >= 0)
            if (nopen == 0)
                % an empty container
                if (~omap)
                    v = cell(0, 1);
                elseif (usemap)
                    v = containers.Map();
                else
                    v = struct();
                end
            elseif (~omap && simplify && d(pos) < 128 && pos + nopen - 1 <= len && all(d(pos:pos + nopen - 1) < 128))
                v = b(pos:pos + nopen - 1);          % a list of positive fixints: a uint8 row
                pos = pos + nopen;
            elseif (~omap && simplify && d(pos) >= 202 && d(pos) <= 211 && mp_uniform(d, pos, nopen, fixlen(d(pos) + 1) + 1, len))
                % a list of numbers of one fixed-size encoding: read at once
                n = fixlen(d(pos) + 1);
                idx = bsxfun(@plus, (pos + 1:pos + n)', (0:nopen - 1) * (n + 1));
                v = mp_num(b(idx(:)'), fixcls{d(pos) + 1}, swap, n, nopen);
                pos = pos + nopen * (n + 1);
            elseif (~omap && simplify && d(pos) > 144 && d(pos) < 160 && pos + 1 <= len && d(pos + 1) >= 202 && d(pos + 1) <= 211 && ...
                    mp_uniform_rows(d, pos, nopen, fixlen(d(pos + 1) + 1) + 1, len))
                % a list of equal-length lists of numbers of one fixed-size encoding: the rows of
                % a matrix, read at once
                m = d(pos) - 144;
                n = fixlen(d(pos + 1) + 1);
                stride = 1 + m * (n + 1);
                first = bsxfun(@plus, pos + 2 + (0:m - 1)' * (n + 1), (0:nopen - 1) * stride);   % m x rows
                idx = bsxfun(@plus, (0:n - 1)', first(:)');
                v = reshape(mp_num(b(idx(:)'), fixcls{d(pos + 1) + 1}, swap, n, m * nopen), m, nopen)';
                pos = pos + nopen * stride;
            else
                % open it: the current container goes on the stack
                lv = lv + 1;
                if (lv > length(stkn))
                    stk{2 * lv} = [];
                    stkkeys{2 * lv} = [];
                    stkn(2 * lv) = 0;
                    stkk(2 * lv) = 0;
                    stkmap(2 * lv) = false;
                    stkwant(2 * lv) = false;
                    stknest(2 * lv) = false;
                end
                stk{lv} = cur;
                stkkeys{lv} = curkeys;
                stkn(lv) = curn;
                stkk(lv) = curk;
                stkmap(lv) = curmap;
                stkwant(lv) = curwant;
                stknest(lv) = curnest;
                cur = cell(1, min(nopen, 16));
                curn = nopen;
                curk = 0;
                curmap = omap;
                curwant = omap;
                if (omap)
                    curkeys = cell(1, min(nopen, 16));
                else
                    curkeys = {};
                    % (its first item an array: fixarray, array16/32, or a 0xc1 typed or unknown-length one)
                    curnest = (d(pos) >= 144 && d(pos) < 160) || d(pos) == 220 || d(pos) == 221 || ...
                              (d(pos) == 193 && pos < len && ((d(pos + 1) >= 202 && d(pos + 1) <= 211) || d(pos + 1) == 195));
                end
                continue
            end
        end

        % hand the value to the containers it completes
        while (true)
            if (~closing)
                if (lv == 0)
                    roots{end + 1} = v; %#ok<AGROW>
                    break
                end
                if (curwant)
                    % a key that is not a short string
                    if (~ischar(v))
                        v = mp_keytext(v);
                    end
                    if (length(v) > 2 && v(1) == '_' && v(end) == '_')
                        needdecode = true;
                    end
                    curkeys{curk + 1} = v;
                    curwant = false;
                    break
                end
                curk = curk + 1;
                cur{curk} = v;
                if (curk < curn)
                    curwant = curmap;
                    if (curn == Inf && curk == length(cur))
                        cur{2 * curk} = [];   % (a container of unknown length grows by doubling)
                        if (curmap)
                            curkeys{2 * curk} = [];
                        end
                    end
                    break
                end
            end
            closing = false;
            % the container is complete: its value goes to the one around it
            if (curn == Inf)
                cur = cur(1:curk);
                curkeys = curkeys(1:min(curk, length(curkeys)));
            end
            if (curk == 0)
                if (~curmap)
                    v = cell(0, 1);
                elseif (usemap)
                    v = containers.Map();
                else
                    v = struct();
                end
            elseif (curmap)
                v = mp_map(curkeys, cur, usemap, namepat);
            else
                v = mp_array(cur, curnest, simplify);
            end
            cur = stk{lv};
            stk{lv} = [];
            curkeys = stkkeys{lv};
            stkkeys{lv} = [];
            curn = stkn(lv);
            curk = stkk(lv);
            curmap = stkmap(lv);
            curwant = stkwant(lv);
            curnest = stknest(lv);
            lv = lv - 1;
        end
    end
catch err
    if (pos > len || strcmp(err.identifier, 'Octave:index-out-of-bounds') || strcmp(err.identifier, 'MATLAB:badsubscript'))
        error('loadmsgpack:format', 'loadmsgpack: the MessagePack data ends early (at byte %d of %d)', min(pos, len), len);
    end
    rethrow(err);
end

if (lv > 0)
    error('loadmsgpack:format', 'loadmsgpack: the MessagePack data ends inside a container');
end

if (isempty(roots))
    data = [];
elseif (length(roots) == 1)
    data = roots{1};
else
    data = roots;
end

%% =========================================================================
function [n, pos] = mp_len(d, pos, nbytes)
% a big-endian length of nbytes after the marker at pos; pos moves past both
n = d(pos + 1:pos + nbytes) * (256 .^ (nbytes - 1:-1:0))';
pos = pos + 1 + nbytes;

%% =========================================================================
function v = mp_num(bytes, cls, swap, n, count)
% big-endian numbers of class cls from their bytes (count of them, n bytes each)
if (nargin < 4)
    n = length(bytes);
    count = 1;
end
if (swap && n > 1)
    bytes = reshape(bytes, n, count);
    bytes = bytes(n:-1:1, :);
end
v = typecast(bytes(:)', cls);

%% =========================================================================
function tf = mp_uniform(d, pos, count, stride, len)
% whether count values from pos all have the marker at pos and its fixed size
last = pos + stride * count - 1;
tf = last <= len && all(d(pos:stride:last) == d(pos));

%% =========================================================================
function tf = mp_uniform_rows(d, pos, count, step, len)
% whether count fixarrays from pos all have its length and its first value's fixed-size marker
m = d(pos) - 144;
stride = 1 + m * step;
last = pos + stride * count - 1;
if (last > len || ~all(d(pos:stride:last) == d(pos)))
    tf = false;
    return
end
markers = bsxfun(@plus, pos + 1 + (0:m - 1)' * step, (0:count - 1) * stride);
tf = all(d(markers(:)) == d(pos + 1));

%% =========================================================================
function s = mp_str(bytes, isoct)
% text: the UTF-8 bytes (Octave), or the characters they encode (MATLAB)
if (isoct || all(bytes < 128))
    s = char(bytes);
else
    s = native2unicode(bytes, 'UTF-8');
end

%% =========================================================================
function s = mp_keytext(v)
% a map key that is not a string, as text
if (isempty(v))
    s = 'null';
elseif (islogical(v))
    if (v)
        s = 'true';
    else
        s = 'false';
    end
elseif (isinteger(v))
    s = sprintf('%d', v);
elseif (isnumeric(v) && isscalar(v))
    s = sprintf('%.17g', v);
else
    error('loadmsgpack:format', 'loadmsgpack: a map key must be a string or a number');
end

%% =========================================================================
function v = mp_map(names, vals, usemap, namepat)
if (usemap)
    v = containers.Map(names, vals, 'UniformValues', false);
    return
end
% names that are not valid field names (one regexp for all of them): through encodevarname
bad = find(cellfun('isempty', regexp(names, namepat, 'once')));
for k = bad
    if (isempty(names{k}))
        names{k} = 'x0x0_';
    else
        names{k} = encodevarname(names{k});
    end
end
try
    v = cell2struct(vals, names, 2);
catch
    % repeated keys: the last value, in the first one's place
    v = struct();
    for k = 1:length(names)
        v.(names{k}) = vals{k};
    end
end

%% =========================================================================
function v = mp_array(v, itemarrays, simplify)
% a list as loadbj gives it: numbers of one size joined (row-major), else a 1 x n cell
if (~simplify || ~isnumeric(v{1}) || isempty(v{1}))
    return
end
sz = size(v{1});
cls = class(v{1});
samecls = true;
for k = 2:length(v)
    e = v{k};
    if (~isnumeric(e) || ~isequal(size(e), sz))
        return
    end
    samecls = samecls && isa(e, cls);
end
if (~samecls)
    v = cellfun(@double, v, 'UniformOutput', false);
end
% n items of shape [d1,...,dk] make an n-by-d1-by-...-by-dk array; a list of numbers is a row,
% a list of one-number lists a column
item = v{1};
if (~itemarrays)
    v = reshape([v{:}], 1, []);
elseif (isscalar(item))
    v = reshape([v{:}], [], 1);
elseif (ismatrix(item) && size(item, 1) == 1)
    v = vertcat(v{:});
else
    nd = ndims(item);
    v = permute(cat(nd + 1, v{:}), [nd + 1, 1:nd]);
end
