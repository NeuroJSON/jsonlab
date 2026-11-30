function [data, mmap] = loadyaml(fname, varargin)
%
% data=loadyaml(fname,opt)
%    or
% [data, mmap]=loadyaml(fname,'param1',value1,'param2',value2,...)
%
% parse a YAML file or string and return a MATLAB data structure
%
% authors: Qianqian Fang (q.fang <at> neu.edu)
% created on 2025/01/01
%
% input:
%      fname: input file name; if fname contains valid YAML syntax,
%             fname will be interpreted as a YAML string
%      opt: same options as loadjson (see loadjson help for details), and
%           Backend ['auto'|'mex'|'m']: 'auto' uses the compiled jdai MEX
%                         backend (from the jdai library) when it is on the
%                         path, and falls back to the .m code for options it
%                         does not handle; 'mex' requires jdai; 'm' never uses it
%
% output:
%      dat: a cell array or struct converted from YAML
%      mmap: (optional) memory-mapping table (see loadjson documentation)
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

opt = varargin2struct(varargin{:});
webopt = jsonopt('WebOptions', {}, opt);

% the compiled backend (the jdai MEX file, from the jdai library) when it is on the path: the same result,
% much faster; options it does not handle, and any error, fall back to the code below
backend = lower(jsonopt('Backend', 'auto', opt));
if (~strcmp(backend, 'm') && exist('jdai_mex', 'file') == 3 && ...
    isempty(regexpi(fname, '^\s*(http|https|ftp|file)://', 'once')))
    try
        [data, needdecode] = jdai.loadyaml(fname, opt);
        if (needdecode && jsonopt('JDataDecode', 1, opt) == 1)
            try
                data = jdatadecode(data, 'Base64', 1, 'Recursive', 1, opt);
            catch
            end
        end
        if (nargout > 1)
            mmap = {};
        end
        return
    catch err
        clear data;                     % the code below starts afresh
        if (strcmp(backend, 'mex'))
            rethrow(err);
        end
    end
end

if (~isempty(regexp(fname, '^\s*(http|https|ftp|file)://', 'once')))
    yamlstr = urlread(fname, webopt{:});
elseif (exist(fname, 'file') && ~exist(fname, 'dir'))
    try
        encoding = jsonopt('Encoding', '', opt);
        if (isempty(encoding))
            yamlstr = fileread(fname);
        else
            fid = fopen(fname, 'r', 'n', encoding);
            yamlstr = fread(fid, '*char')';
            fclose(fid);
        end
    catch
        try
            yamlstr = urlread(fname, webopt{:});
        catch
            yamlstr = urlread(['file://', fullfile(pwd, fname)]);
        end
    end
else
    yamlstr = fname;
end

if (jsonopt('Raw', 0, opt))
    data = yamlstr;
    if (nargout > 1)
        mmap = {};
    end
    return
end

opt.simplifycell = jsonopt('SimplifyCell', 1, opt);
opt.simplifycellarray = jsonopt('SimplifyCellArray', opt.simplifycell, opt);
opt.usemap = jsonopt('UseMap', 0, opt);
opt.unpackhex = jsonopt('UnpackHex', 1, opt);
opt.fastarrayparser = jsonopt('FastArrayParser', 1, opt);


if (~ischar(yamlstr))
    yamlstr = char(yamlstr);
end

% the YAML reader below follows the jdai library's reader (src/yaml.cpp): lines are read as
% nested blocks (mappings, lists, inline values), with multi-line strings, block scalars (| and >),
% flow collections over several lines, anchors, aliases, merge keys (<<), tags and documents
P = yaml_lines(yamlstr(:)', opt);
docs = yaml_documents(P);

if (isempty(docs))
    data = [];
elseif (length(docs) == 1)
    data = docs{1};
else
    data = docs;
end

if (jsonopt('JDataDecode', 1, opt) == 1)
    try
        data = jdatadecode(data, 'Base64', 1, 'Recursive', 1, opt);
    catch
    end
end

if (nargout > 1)
    mmap = {};
end

%% =========================================================================
function P = yaml_lines(s, opt)
% the lines of the text: start (st), content start (b, after the indentation), end (e, before
% "\r\n"/"\n"), content end (ce, before a comment and trailing blanks), indentation and blank lines;
% indices are inclusive (ce < b: no content)

if (length(s) >= 3 && all(double(s(1:3)) == [239 187 191]))
    s = s(4:end);                       % a UTF-8 byte-order mark (Octave)
elseif (~isempty(s) && double(s(1)) == 65279)
    s = s(2:end);                       % a byte-order mark (MATLAB)
end

n = length(s);
nl = find(s == 10);
st = [1, nl + 1];
en = [nl - 1, n];
if (~isempty(nl) && nl(end) == n)
    st(end) = [];                       % no line after the last line break
    en(end) = [];
end
if (n == 0)
    st = zeros(1, 0);
    en = zeros(1, 0);
end
idx = find(en >= st);
cr = s(en(idx)) == 13;
en(idx(cr)) = en(idx(cr)) - 1;

% the first non-blank character at or after each position, the last at or before it
isblank = (s == 32 | s == 9);
nb = 1:n + 1;
nb([isblank, false]) = n + 1;
nb = fliplr(cummin(fliplr(nb)));
pb = 1:n;
pb(isblank) = 0;
pb = [0, cummax(pb)];

b = min(nb(st), en + 1);
ce = max(pb(en + 1), b - 1);

% comments: '#' at the content's start or after a blank, outside quotes
hp = find(s == '#');
if (~isempty(hp))
    prevblank = false(size(hp));
    m = hp > 1;
    prevblank(m) = isblank(hp(m) - 1);
    hp = hp(hp == 1 | prevblank | ismember(hp, b));
    if (~isempty(hp))
        lineof = 1 + cumsum([0, s(1:end - 1) == 10]);
        hl = unique(lineof(hp));
        hl = hl(hl <= length(st));
        for k = hl
            if (b(k) <= en(k))
                ce(k) = yaml_content_end(s, b(k), en(k));
            end
        end
    end
end

P.s = s;
P.st = st;
P.b = b;
P.e = en;
P.ce = ce;
P.ind = b - st;
P.blank = ce < b;
P.opt = opt;
P.isoctave = exist('OCTAVE_VERSION', 'builtin') ~= 0;
P.endl = 0;
P.anchors = [];

% "---" and "..." document markers at column 0
P.dashes = false(size(st));
P.dots = false(size(st));
cand = find(P.ind == 0 & ~P.blank & en - b + 1 >= 3);
for k = cand
    w = s(b(k):b(k) + 2);
    if ((all(w == '-') || all(w == '.')) && (en(k) - b(k) + 1 == 3 || s(b(k) + 3) == 32 || s(b(k) + 3) == 9))
        P.dashes(k) = w(1) == '-';
        P.dots(k) = w(1) == '.';
    end
end

% the characters of numbers (and of flow lists of numbers)
P.numchars = false(1, 256);
P.numchars(double('0123456789+-.eE') + 1) = true;
P.flownum = P.numchars;
P.flownum(double([',[] ', char([9 10])]) + 1) = true;

%% =========================================================================
function k = yaml_content_end(s, b, e)
q = 0;
k = b;
while (k <= e)
    c = s(k);
    if (q)
        if (q == '"' && c == '\')
            k = k + 1;
        elseif (c == q)
            if (q == '''' && k < e && s(k + 1) == '''')
                k = k + 1;
            else
                q = 0;
            end
        end
    else
        if (c == '#' && (k == b || s(k - 1) == 32 || s(k - 1) == 9))
            break
        end
        % a quote opens a quoted scalar only where a scalar can start
        if ((c == '"' || c == '''') && (k == b || any(s(k - 1) == [' ', char(9), '[{,:-'])))
            q = c;
        end
    end
    k = k + 1;
end
k = k - 1;
while (k >= b && (s(k) == 32 || s(k) == 9))
    k = k - 1;
end

%% =========================================================================
function docs = yaml_documents(P)
% the documents: up to each "---" or "..." at column 0; directives (%YAML) before them skipped
docs = {};
N = length(P.st);
k = 1;
while (k <= N && (P.blank(k) || P.s(P.b(k)) == '%'))
    k = k + 1;
end

while (k <= N)
    first = k;
    last = k;
    marker = false;
    ov = [];

    if (P.dashes(k))
        marker = true;
        c = yaml_skip_blanks(P.s, P.b(k) + 3, P.ce(k));
        if (c <= P.ce(k))
            ov = [c, 0];                % "--- value": the value starts there (as if at column 0)
        else
            first = k + 1;
        end
        last = k + 1;
    end

    while (last <= N && ~P.dashes(last) && ~P.dots(last))
        last = last + 1;
    end

    P.endl = last - 1;
    P.anchors = containers.Map('KeyType', 'char', 'ValueType', 'any');
    i = first;
    if (isempty(ov))
        while (i <= P.endl && P.blank(i))
            i = i + 1;
        end
    end

    if (i <= P.endl)
        [v, i] = yaml_block(P, i, ov, -1);
        while (i <= P.endl && P.blank(i))
            i = i + 1;
        end
        if (i <= P.endl)
            yaml_bad(i, 'unexpected content (indentation?)');
        end
        docs{end + 1} = v; %#ok<AGROW>
    elseif (marker)
        docs{end + 1} = []; %#ok<AGROW>
    end

    k = last;
    if (k <= N && P.dots(k))
        k = k + 1;
        while (k <= N && (P.blank(k) || P.s(P.b(k)) == '%'))
            k = k + 1;
        end
    end
end

%% =========================================================================
function yaml_bad(line, msg)
error('loadyaml:syntax', 'loadyaml: line %d: %s', line, msg);

%% =========================================================================
function a = yaml_skip_blanks(s, a, e)
while (a <= e && (s(a) == 32 || s(a) == 9))
    a = a + 1;
end

%% =========================================================================
function tf = yaml_seq_entry(P, i, b)
% "-" alone or "- ..." at the content's start
ce = P.ce(i);
tf = b <= ce && P.s(b) == '-' && (b == ce || P.s(b + 1) == 32 || P.s(b + 1) == 9);

%% =========================================================================
function k = yaml_close_quote(s, a, e)
% the closing quote of the string opened at s(a), up to s(e); 0 when it does not close there
q = s(a);
k = 0;
qs = find(s(a + 1:e) == q) + a;
t = 1;
while (t <= length(qs))
    p = qs(t);
    if (q == '"')
        nbs = 0;
        while (s(p - 1 - nbs) == '\')
            nbs = nbs + 1;
        end
        if (mod(nbs, 2) == 0)
            k = p;
            return
        end
        t = t + 1;
    else
        if (t < length(qs) && qs(t + 1) == p + 1)
            t = t + 2;                  % '' inside a single-quoted string
            continue
        end
        k = p;
        return
    end
end

%% =========================================================================
function k = yaml_key_colon(P, i, b)
% the ':' that ends a mapping key on line i (followed by a blank or the end, outside quotes), or 0
s = P.s;
e = P.ce(i);
k = 0;
if (b > e)
    return
end
c = s(b);
if (c == '"' || c == '''')
    j = yaml_close_quote(s, b, e);
    if (j == 0)
        return
    end
    j = yaml_skip_blanks(s, j + 1, e);
    if (j <= e && s(j) == ':' && (j == e || s(j + 1) == 32 || s(j + 1) == 9))
        k = j;
    end
    return
end
if (any(c == '[{|>*'))
    return                              % a flow collection, a block scalar or an alias
end
cp = find(s(b:e) == ':') + b - 1;
for j = cp
    if (j == e || s(j + 1) == 32 || s(j + 1) == 9)
        k = j;
        return
    end
end

%% =========================================================================
function [anchor, tag, a] = yaml_props(s, a, e)
% &anchor and !tag at s(a..e), in either order; a moves past them (a tag keeps one '!' less)
anchor = '';
tag = '';
for pass = 1:2
    if (a > e || (s(a) ~= '&' && s(a) ~= '!'))
        break
    end
    k = a + 1;
    while (k <= e && ~any(s(k) == [' ', char(9), ',]}']))
        k = k + 1;
    end
    if (s(a) == '&')
        anchor = s(a + 1:k - 1);
    else
        tag = s(a + 1:k - 1);
    end
    a = yaml_skip_blanks(s, k, e);
end

%% =========================================================================
function yaml_remember(P, anchor, v)
if (~isempty(anchor))
    P.anchors(anchor) = v;              %#ok<NASGU> (a handle object)
end

%% =========================================================================
function v = yaml_alias(P, line, name)
if (~isKey(P.anchors, name))
    yaml_bad(line, ['an alias to an unknown anchor: *', name]);
end
v = P.anchors(name);

%% =========================================================================
function [v, i] = yaml_block(P, i, ov, parent)
% the node at line i, nested deeper than parent: a mapping, a list or an inline value; a missing
% node (the next line not deeper) is []; ov = [content start, indentation] overrides line i's
if (isempty(ov))
    while (i <= P.endl && P.blank(i))
        i = i + 1;
    end
    if (i > P.endl || P.ind(i) <= parent)
        v = [];
        return
    end
    cb = P.b(i);
    cind = P.ind(i);
else
    cb = ov(1);
    cind = ov(2);
    if (cind <= parent)
        v = [];
        return
    end
end

if (yaml_seq_entry(P, i, cb))
    [v, i] = yaml_sequence(P, i, [cb, cind], cind);
    return
end

% node properties: alone on their line (the node follows), or before an inline value
[anchor, tag, a] = yaml_props(P.s, cb, P.ce(i));
if (a ~= cb)
    if (a > P.ce(i))
        [v, i] = yaml_block(P, i + 1, [], parent);
        if (isempty(v) && isnumeric(v) && strcmp(tag, '!str'))
            v = char(zeros(1, 0));      % "!!str" with no node: an empty string
        end
        yaml_remember(P, anchor, v);
        return
    end
    if (yaml_key_colon(P, i, cb) == 0 || any(P.s(a) == '[{"'''))
        [v, i] = yaml_inline(P, i, a, parent, anchor, tag);
        return
    end
end

if (yaml_key_colon(P, i, cb) > 0)
    [v, i] = yaml_mapping(P, i, [cb, cind], cind);
    return
end
[v, i] = yaml_inline(P, i, cb, parent, '', '');

%% =========================================================================
function [v, i] = yaml_sequence(P, i, ov, ind)
% a block list at indentation ind
items = {};
first = true;
while (true)
    if (first && ~isempty(ov))
        cb = ov(1);
        cind = ov(2);
    else
        while (i <= P.endl && P.blank(i))
            i = i + 1;
        end
        if (i > P.endl)
            break
        end
        cb = P.b(i);
        cind = P.ind(i);
    end
    first = false;

    if (cind ~= ind || ~yaml_seq_entry(P, i, cb))
        if (cind > ind)
            yaml_bad(i, 'unexpected indentation in a list');
        end
        break
    end

    rest = yaml_skip_blanks(P.s, cb + 1, P.ce(i));
    if (rest > P.ce(i))
        [x, i] = yaml_block(P, i + 1, [], ind);     % "-" alone: the item on the next lines
    else
        [x, i] = yaml_block(P, i, [rest, rest - P.st(i)], ind);
    end
    items{end + 1} = x; %#ok<AGROW>
end
v = yaml_list(items, P.opt);

%% =========================================================================
function v = yaml_list(items, opt)
if (isempty(items))
    v = {};
elseif (opt.simplifycell)
    v = yaml_simplify_cell(items);
else
    v = items;
end

%% =========================================================================
function key = yaml_key_text(P, line, a, e)
s = P.s;
while (e >= a && (s(e) == 32 || s(e) == 9))
    e = e - 1;
end
if (a <= e && (s(a) == '"' || s(a) == ''''))
    key = yaml_quoted(P, s(a:e), 1, line);
    return
end
if (a <= e && s(a) == '?')
    yaml_bad(line, 'complex keys ("? ") are not read');
end
if (a <= e && (s(a) == '&' || s(a) == '!'))
    % "!!str key:", "&a key:": the key after its properties
    [anchor, tag_, b] = yaml_props(s, a, e); %#ok<ASGLU>
    if (b <= e && b > a)
        key = yaml_key_text(P, line, b, e);
        yaml_remember(P, anchor, key);
        return
    end
end
key = s(a:e);

%% =========================================================================
function [v, i] = yaml_mapping(P, i, ov, ind)
% a block mapping at indentation ind
keys = {};
vals = {};
merges = {};
first = true;
while (true)
    if (first && ~isempty(ov))
        cb = ov(1);
        cind = ov(2);
    else
        while (i <= P.endl && P.blank(i))
            i = i + 1;
        end
        if (i > P.endl)
            break
        end
        cb = P.b(i);
        cind = P.ind(i);
    end
    first = false;

    if (cind ~= ind)
        if (cind > ind)
            yaml_bad(i, 'unexpected indentation in a mapping');
        end
        break
    end
    if (yaml_seq_entry(P, i, cb))
        break                           % a list after "key:" at the same indentation ends here
    end

    colon = yaml_key_colon(P, i, cb);
    if (colon == 0)
        yaml_bad(i, 'a mapping entry without "key: "');
    end
    key = yaml_key_text(P, i, cb, colon - 1);
    a = yaml_skip_blanks(P.s, colon + 1, P.ce(i));
    [anchor, tag, a] = yaml_props(P.s, a, P.ce(i));

    if (a > P.ce(i))
        % the value on the next lines: deeper, or a list at the key's indentation
        i = i + 1;
        while (i <= P.endl && P.blank(i))
            i = i + 1;
        end
        if (i <= P.endl && P.ind(i) == ind && yaml_seq_entry(P, i, P.b(i)))
            [val, i] = yaml_sequence(P, i, [], ind);
        else
            [val, i] = yaml_block(P, i, [], ind);
        end
        yaml_remember(P, anchor, val);
    else
        [val, i] = yaml_inline(P, i, a, ind, anchor, tag);
    end

    if (strcmp(key, '<<'))
        merges{end + 1} = val; %#ok<AGROW>
        continue
    end
    keys{end + 1} = key; %#ok<AGROW>
    vals{end + 1} = val; %#ok<AGROW>
end

% the merged keys first (an earlier merge wins), then the mapping's own: an own key that was
% merged keeps the merged key's place, a repeated key the first one's place (the last one wins)
v = struct();
for k = 1:length(merges)
    src = merges{k};
    if (~iscell(src))
        src = num2cell(src);
    end
    for j = 1:numel(src)
        if (~isstruct(src{j}))
            yaml_bad(max(i - 1, 1), '"<<" merges a mapping (or a list of them)');
        end
        fn = fieldnames(src{j});
        for q = 1:length(fn)
            if (~isfield(v, fn{q}))
                v.(fn{q}) = src{j}.(fn{q});
            end
        end
    end
end
for k = 1:length(keys)
    v.(yaml_field(keys{k}, P.opt)) = vals{k};
end

%% =========================================================================
function [v, i] = yaml_inline(P, i, a, parent, anchor, tag)
% the value at s(a) on line i (after "key:" or "- "): an alias, a block scalar, a flow collection
% (joined with the next lines until its brackets close), a quoted string, or a plain scalar
% (continued on deeper lines); i moves past it
s = P.s;
ce = P.ce(i);
if (isempty(anchor) && isempty(tag))
    [anchor, tag, a] = yaml_props(s, a, ce);
end
if (a > ce)
    [v, i] = yaml_block(P, i + 1, [], parent);
    yaml_remember(P, anchor, v);
    return
end

c = s(a);
line = i;

if (c == '*')
    v = yaml_alias(P, i, s(a + 1:ce));
    i = i + 1;
    return
end

if (c == '|' || c == '>')
    [v, i] = yaml_block_scalar(P, i, parent, a);
    yaml_remember(P, anchor, v);
    return
end

if (c == '[' || c == '{')
    t = s(a:ce);
    i = i + 1;
    while (~yaml_balanced(t) && i <= P.endl)
        if (~P.blank(i))
            t = [t, char(10), s(P.b(i):P.ce(i))]; %#ok<AGROW>
        end
        i = i + 1;
    end

    % rectangular numeric arrays: the fast parser
    if (c == '[' && P.opt.fastarrayparser && t(end) == ']' && length(t) > 2 && yaml_all_in(t, P.flownum))
        [v, ok] = yaml_fast_numeric(t(2:end - 1));
        if (ok)
            yaml_remember(P, anchor, v);
            return
        end
    end

    [v, at] = yaml_flow(P, t, 1, line);
    at = yaml_skip_ws(t, at);
    if (at <= length(t))
        yaml_bad(line, 'unexpected text after a flow collection');
    end
    yaml_remember(P, anchor, v);
    return
end

if (c == '"' || c == '''')
    % a quoted string may continue on the next lines (yaml_quoted folds the line breaks)
    t = s(a:P.e(i));
    i = i + 1;
    while (yaml_close_quote(t, 1, length(t)) == 0 && i <= P.endl)
        t = [t, char(10), s(P.b(i):P.e(i))]; %#ok<AGROW>
        i = i + 1;
    end
    [v, at] = yaml_quoted(P, t, 1, line);
    at = yaml_skip_ws(t, at);
    if (at <= length(t) && t(at) ~= '#')
        yaml_bad(line, 'unexpected text after a quoted string');
    end
    yaml_remember(P, anchor, v);
    return
end

% a plain scalar, continued on deeper lines (a line break folds to a space, empty lines to
% newlines; a deeper "- x" continues the text)
t = s(a:ce);
i = i + 1;
while (i <= P.endl)
    if (P.blank(i))
        k = i;
        while (k <= P.endl && P.blank(k))
            k = k + 1;
        end
        if (k <= P.endl && P.ind(k) > parent && yaml_key_colon(P, k, P.b(k)) == 0)
            t = [t, repmat(char(10), 1, k - i)]; %#ok<AGROW>
            i = k;
            continue
        end
        break
    end
    if (P.ind(i) <= parent || yaml_key_colon(P, i, P.b(i)) > 0)
        break
    end
    t = [t, char(10), s(P.b(i):P.ce(i))]; %#ok<AGROW>
    i = i + 1;
end
t = yaml_fold_plain(t);
if (strcmp(tag, '!str'))
    v = t;
else
    v = yaml_resolve(t, P.numchars);
end
yaml_remember(P, anchor, v);

%% =========================================================================
function [r, i] = yaml_block_scalar(P, i, parent, a)
% a literal (|) or folded (>) block scalar: its header at s(a) on line i, its lines deeper than
% parent
s = P.s;
line = i;
folded = s(a) == '>';
chomp = 0;
explicit = 0;
for k = a + 1:P.ce(i)
    c = s(k);
    if (c == '+' || c == '-')
        chomp = c;
    elseif (c >= '1' && c <= '9')
        explicit = c - '0';
    elseif (c ~= 32 && c ~= 9)
        yaml_bad(line, 'unexpected text after a block scalar''s indicator');
    end
end
i = i + 1;

% its indentation: given, or that of its first non-blank line
if (explicit)
    ind = max(parent, 0) + explicit;
else
    ind = -1;
end
rows = {};
while (i <= P.endl)
    if (P.b(i) > P.e(i))
        % an empty line (a comment here is content); spaces beyond the indentation are content
        w = P.e(i) - P.st(i) + 1;
        if (ind >= 0 && w > ind)
            rows{end + 1} = s(P.st(i) + ind:P.e(i)); %#ok<AGROW>
        else
            rows{end + 1} = ''; %#ok<AGROW>
        end
        i = i + 1;
        continue
    end
    if (ind < 0)
        if (P.ind(i) <= parent)
            break
        end
        ind = P.ind(i);
    end
    if (P.ind(i) < ind)
        break
    end
    rows{end + 1} = s(P.st(i) + ind:P.e(i)); %#ok<AGROW>
    i = i + 1;
end

% trailing empty lines belong to the scalar only for keep (+)
used = length(rows);
while (used > 0 && isempty(rows{used}))
    used = used - 1;
end

nl = char(10);
parts = cell(1, 2 * used + 2);
np = 0;
if (folded)
    % a line break between two text lines folds to a space, or goes when empty lines follow it
    % (each a newline); it stays around more-indented lines
    empties = 0;
    prev = -1;                          % the last text line: -1 none, 0 normal, 1 more-indented
    for k = 1:used
        row = rows{k};
        if (isempty(row))
            empties = empties + 1;
            continue
        end
        more = row(1) == 32 || row(1) == 9;
        np = np + 1;
        if (prev < 0)
            parts{np} = repmat(nl, 1, empties);
        elseif (prev == 0 && ~more)
            if (empties)
                parts{np} = repmat(nl, 1, empties);
            else
                parts{np} = ' ';
            end
        else
            parts{np} = repmat(nl, 1, empties + 1);
        end
        np = np + 1;
        parts{np} = row;
        empties = 0;
        prev = more;
    end
else
    for k = 1:used
        if (k > 1)
            np = np + 1;
            parts{np} = nl;
        end
        np = np + 1;
        parts{np} = rows{k};
    end
end
if (chomp ~= '-' && used > 0)
    np = np + 1;
    parts{np} = nl;
end
if (chomp == '+')
    np = np + 1;
    parts{np} = repmat(nl, 1, length(rows) - used);
end
r = [parts{1:np}];
if (isempty(r))
    r = char(zeros(1, 0));              % an empty string, as a quoted "" reads
end

%% =========================================================================
function tf = yaml_balanced(t)
% whether every bracket of a flow collection's text is closed (quotes skipped; a quote opens only
% where a scalar can start, so an apostrophe inside a plain scalar opens nothing)
if (~any(t == '"' | t == ''''))
    tf = sum(t == '[' | t == '{') <= sum(t == ']' | t == '}');
    return
end
depth = 0;
q = 0;
k = 1;
n = length(t);
while (k <= n)
    c = t(k);
    if (q)
        if (q == '"' && c == '\')
            k = k + 1;
        elseif (c == q)
            q = 0;
        end
    elseif ((c == '"' || c == '''') && (k == 1 || any(t(k - 1) == [' ', char([9 10]), '[{,:'])))
        q = c;
    elseif (c == '[' || c == '{')
        depth = depth + 1;
    elseif (c == ']' || c == '}')
        depth = depth - 1;
    end
    k = k + 1;
end
tf = depth <= 0;

%% =========================================================================
function k = yaml_skip_ws(t, k)
n = length(t);
while (k <= n && (t(k) == 32 || t(k) == 9 || t(k) == 10 || t(k) == 13))
    k = k + 1;
end

%% =========================================================================
function [f, at] = yaml_fold_breaks(t, at)
% the folding of a line break just before t(at), with the blanks and further breaks after it (at
% moves past them): one break is a space, n breaks are n - 1 newlines
n = 1;
len = length(t);
while (at <= len && (t(at) == 10 || t(at) == 32 || t(at) == 9 || t(at) == 13))
    n = n + (t(at) == 10);
    at = at + 1;
end
if (n == 1)
    f = ' ';
else
    f = repmat(char(10), 1, n - 1);
end

%% =========================================================================
function r = yaml_fold_plain(t)
% a plain scalar's lines (joined by "\n") folded: the blanks around each break go
if (~any(t == 10))
    r = t;
    return
end
r = '';
at = 1;
len = length(t);
while (at <= len)
    k = find(t(at:end) == 10, 1);
    if (isempty(k))
        r = [r, t(at:end)]; %#ok<AGROW>
        break
    end
    k = at + k - 1;
    piece = t(at:k - 1);
    e = length(piece);
    while (e > 0 && (piece(e) == 32 || piece(e) == 9))
        e = e - 1;
    end
    [f, at] = yaml_fold_breaks(t, k + 1);
    r = [r, piece(1:e), f]; %#ok<AGROW>
end

%% =========================================================================
function [r, at] = yaml_quoted(P, t, at, line)
% a single- or double-quoted string at t(at) (at moves past it); line breaks fold as in YAML
q = t(at);
at = at + 1;
len = length(t);
r = '';
hard = 0;                               % r up to here may not lose trailing blanks (escapes)
if (q == '''')
    special = find(t == '''' | t == 10);
else
    special = find(t == '"' | t == '\' | t == 10);
end
special = special(special >= at);
si = 1;

while (true)
    while (si <= length(special) && special(si) < at)
        si = si + 1;
    end
    if (si > length(special))
        yaml_bad(line, 'an unterminated quoted string');
    end
    p = special(si);
    r = [r, t(at:p - 1)]; %#ok<AGROW>
    c = t(p);
    at = p + 1;

    if (c == 10)
        % a line break: the blanks around it go; one break folds to a space, n breaks to n - 1
        % newlines
        e = length(r);
        while (e > hard && (r(e) == 32 || r(e) == 9))
            e = e - 1;
        end
        [f, at] = yaml_fold_breaks(t, at);
        r = [r(1:e), f];
        continue
    end

    if (q == '''')
        if (at <= len && t(at) == '''')
            r = [r, '''']; %#ok<AGROW>
            at = at + 1;
            continue
        end
        return
    end

    if (c == '"')
        return
    end

    % an escape
    if (at > len)
        yaml_bad(line, 'an unterminated escape');
    end
    e = t(at);
    at = at + 1;
    hex = 0;
    switch (e)
        case '0'
            x = char(0);
        case 'a'
            x = char(7);
        case 'b'
            x = char(8);
        case {'t', char(9)}
            x = char(9);
        case 'n'
            x = char(10);
        case 'v'
            x = char(11);
        case 'f'
            x = char(12);
        case 'r'
            x = char(13);
        case 'e'
            x = char(27);
        case ' '
            x = ' ';
        case '"'
            x = '"';
        case '/'
            x = '/';
        case '\'
            x = '\';
        case 'N'
            x = yaml_char(hex2dec('85'), P.isoctave);
        case '_'
            x = yaml_char(hex2dec('A0'), P.isoctave);
        case 'L'
            x = yaml_char(hex2dec('2028'), P.isoctave);
        case 'P'
            x = yaml_char(hex2dec('2029'), P.isoctave);
        case 'x'
            hex = 2;
        case 'u'
            hex = 4;
        case 'U'
            hex = 8;
        case char(10)
            % an escaped line break: the lines are joined (empty lines after it are newlines)
            [f, at] = yaml_fold_breaks(t, at);
            if (f(1) == ' ')
                f = '';
            end
            r = [r, f]; %#ok<AGROW>
            hard = length(r);
            continue
        otherwise
            yaml_bad(line, ['an unknown escape: \', e]);
    end
    if (hex)
        if (at + hex - 1 > len || ~all(isstrprop(t(at:at + hex - 1), 'xdigit')))
            yaml_bad(line, 'a bad or truncated hex escape');
        end
        cp = hex2dec(t(at:at + hex - 1));
        at = at + hex;
        % a UTF-16 surrogate pair
        if (hex == 4 && cp >= 55296 && cp <= 56319 && at + 5 <= len && t(at) == '\' && t(at + 1) == 'u' && ...
            all(isstrprop(t(at + 2:at + 5), 'xdigit')))
            lo = hex2dec(t(at + 2:at + 5));
            if (lo >= 56320 && lo <= 57343)
                cp = 65536 + (cp - 55296) * 1024 + (lo - 56320);
                at = at + 6;
            end
        end
        if (hex == 2)
            x = char(cp);               % \xHH: the byte
        else
            x = yaml_char(cp, P.isoctave);
        end
    end
    r = [r, x]; %#ok<AGROW>
    hard = length(r);
end

%% =========================================================================
function c = yaml_char(cp, isoctave)
% a Unicode code point as text: UTF-8 bytes in Octave, UTF-16 in MATLAB
if (isoctave)
    if (cp < 128)
        b = cp;
    elseif (cp < 2048)
        b = [192 + floor(cp / 64), 128 + mod(cp, 64)];
    elseif (cp < 65536)
        b = [224 + floor(cp / 4096), 128 + mod(floor(cp / 64), 64), 128 + mod(cp, 64)];
    else
        b = [240 + floor(cp / 262144), 128 + mod(floor(cp / 4096), 64), 128 + mod(floor(cp / 64), 64), 128 + mod(cp, 64)];
    end
    c = char(b);
elseif (cp >= 65536)
    cp = cp - 65536;
    c = char([55296 + floor(cp / 1024), 56320 + mod(cp, 1024)]);
else
    c = char(cp);
end

%% =========================================================================
function [v, at, keytext] = yaml_flow(P, t, at, line)
% a flow node at t(at): [..], {..}, a quoted or plain scalar, an alias; keytext is a scalar's
% text (as a key)
len = length(t);
at = yaml_skip_ws(t, at);
if (at > len)
    yaml_bad(line, 'a flow collection ends early');
end
keytext = [];

% properties
anchor = '';
tag = '';
while (at <= len && (t(at) == '&' || t(at) == '!'))
    k = at + 1;
    while (k <= len && ~any(t(k) == [' ', char([9 10]), ',]}']))
        k = k + 1;
    end
    if (t(at) == '&')
        anchor = t(at + 1:k - 1);
    else
        tag = t(at + 1:k - 1);
    end
    at = yaml_skip_ws(t, k);
end

if (at <= len)
    c = t(at);
else
    c = ',';
end

if (c == '[')
    at = at + 1;
    items = {};
    while (true)
        at = yaml_skip_ws(t, at);
        if (at <= len && t(at) == ']')
            at = at + 1;
            break
        end
        [x, at, xkey] = yaml_flow(P, t, at, line);
        at = yaml_skip_ws(t, at);
        % "[a: 1]": a one-pair mapping inside a flow list
        if (at <= len && t(at) == ':')
            at = at + 1;
            [y, at] = yaml_flow_after_colon(P, t, at, line);
            x = struct();
            x.(yaml_field(yaml_flow_key(xkey, line), P.opt)) = y;
            at = yaml_skip_ws(t, at);
        end
        items{end + 1} = x; %#ok<AGROW>
        if (at <= len && t(at) == ',')
            at = at + 1;
            continue
        end
        if (at <= len && t(at) == ']')
            at = at + 1;
            break
        end
        yaml_bad(line, ''','' or '']'' was expected in a flow list');
    end
    v = yaml_list(items, P.opt);
elseif (c == '{')
    at = at + 1;
    v = struct();
    while (true)
        at = yaml_skip_ws(t, at);
        if (at <= len && t(at) == '}')
            at = at + 1;
            break
        end
        [k_, at, xkey] = yaml_flow(P, t, at, line); %#ok<ASGLU>
        at = yaml_skip_ws(t, at);
        val = [];
        if (at <= len && t(at) == ':')
            at = at + 1;
            [val, at] = yaml_flow_after_colon(P, t, at, line);
            at = yaml_skip_ws(t, at);
        end
        v.(yaml_field(yaml_flow_key(xkey, line), P.opt)) = val;
        if (at <= len && t(at) == ',')
            at = at + 1;
            continue
        end
        if (at <= len && t(at) == '}')
            at = at + 1;
            break
        end
        yaml_bad(line, ''','' or ''}'' was expected in a flow mapping');
    end
elseif (c == '"' || c == '''')
    [v, at] = yaml_quoted(P, t, at, line);
    keytext = v;
elseif (c == '*')
    k = at + 1;
    while (k <= len && ~any(t(k) == [' ', char([9 10]), ',]}']))
        k = k + 1;
    end
    v = yaml_alias(P, line, t(at + 1:k - 1));
    at = k;
else
    % a plain scalar: up to ',', ']', '}' or ': ' (or ':' before an indicator or the end)
    k = at;
    while (k <= len)
        d = t(k);
        if (d == ',' || d == ']' || d == '}')
            break
        end
        if (d == ':' && (k == len || any(t(k + 1) == [' ', char([9 10]), ',]}'])))
            break
        end
        if (d == '#' && k > at && any(t(k - 1) == [32 9 10]))
            break
        end
        k = k + 1;
    end
    e = k - 1;
    while (e >= at && any(t(e) == [32 9 10]))
        e = e - 1;
    end
    str = yaml_fold_plain(t(at:e));
    at = k;
    keytext = str;
    if (strcmp(tag, '!str'))
        v = str;
    else
        v = yaml_resolve(str, P.numchars);
    end
end
yaml_remember(P, anchor, v);

%% =========================================================================
function name = yaml_field(key, opt)
% a key as a struct field name (an empty key is x0x0_, as loadjson names it)
if (isempty(key))
    name = 'x0x0_';
else
    name = encodevarname(key, opt);
end

%% =========================================================================
function key = yaml_flow_key(keytext, line)
if (~ischar(keytext))
    yaml_bad(line, 'a collection as a key is not read');
end
key = keytext;

%% =========================================================================
function [v, at] = yaml_flow_after_colon(P, t, at, line)
at = yaml_skip_ws(t, at);
if (at > length(t) || any(t(at) == ',}]'))
    v = [];                             % "{a: }": null
    return
end
[v, at] = yaml_flow(P, t, at, line);

%% =========================================================================
function val = yaml_resolve(str, numchars)
% a plain scalar's value: null (~), true/yes/on, false/no/off, .inf, .nan, a number (also 0x hex
% and 0o octal), or the text
len = length(str);
if (len == 0 || (len == 1 && str == '~'))
    val = [];
    return
end
if (len <= 5)
    switch (lower(str))
        case 'null'
            val = [];
            return
        case {'true', 'yes', 'on'}
            val = true;
            return
        case {'false', 'no', 'off'}
            val = false;
            return
        case {'.inf', '+.inf'}
            val = Inf;
            return
        case '-.inf'
            val = -Inf;
            return
        case '.nan'
            val = NaN;
            return
    end
end
c = str(1);
if (~((c >= '0' && c <= '9') || c == '-' || c == '+' || c == '.'))
    val = str;
    return
end
% a YAML number only: str2double also reads 13i (complex), inf and 1,000 (MATLAB)
if (yaml_all_in(str, numchars))
    num = str2double(str);
    % (a number too large for a double, as hex digits with an "E" in them can be, stays text)
    if (~isnan(num) && isreal(num) && ~isinf(num))
        val = num;
        return
    end
end
if (len > 2 && c == '0')
    if ((str(2) == 'x' || str(2) == 'X') && all(isstrprop(str(3:end), 'xdigit')))
        h = str(3:end);
        if (length(h) > 13)
            % beyond 2^52: the high and low halves, so the double is rounded once
            val = hex2dec(h(1:end - 8)) * 4294967296 + hex2dec(h(end - 7:end));
        else
            val = hex2dec(h);
        end
        return
    end
    if (str(2) == 'o' && all(str(3:end) >= '0' & str(3:end) <= '7'))
        val = base2dec(str(3:end), 8);
        return
    end
end
val = str;

%% =========================================================================
function tf = yaml_all_in(t, table)
% whether every character of t is in a 256-entry table
d = double(t);
tf = all(d < 256) && all(table(d + 1));

%% =========================================================================
function [val, ok] = yaml_fast_numeric(str)
% a rectangular list of numbers in flow style ("1, 2, 3" or "[1, 2], [3, 4]") read at once
ok = false;
val = [];
if (any(str == '['))
    [val, ok] = yaml_fast_parse_nested_numeric(str);
else
    [val, ok] = yaml_fast_parse_1d_numeric(str);
end

%% =========================================================================
function [val, success] = yaml_fast_parse_1d_numeric(str)
success = false;
val = {};
str(str == ' ') = '';
if (isempty(str))
    return
end
[nums, count_, errmsg_, nextidx] = sscanf(str, '%f,', [1, inf]); %#ok<ASGLU>
if (~isempty(nums) && nextidx > length(str))   % all of it read ("2.3.1" is no number)
    val = nums;
    success = true;
end

%% =========================================================================
function [val, success] = yaml_fast_parse_nested_numeric(str)
success = false;
val = {};

teststr = str;
teststr(teststr == '[' | teststr == ']' | teststr == ',') = ' ';
[nums, count] = sscanf(teststr, '%f', inf);
if (count == 0)
    return
end

[dims, isvalid] = yaml_detect_array_dims(str);
if (~isvalid || isempty(dims) || prod(dims) ~= count)
    return
end

try
    if (length(dims) == 1)
        val = nums(:)';
    elseif (length(dims) == 2)
        val = reshape(nums, [dims(2), dims(1)])';
    else
        val = reshape(nums, fliplr(dims));
        val = permute(val, length(dims):-1:1);
    end
    success = true;
catch
end

%% =========================================================================
function [dims, isvalid] = yaml_detect_array_dims(str)
dims = [];
isvalid = false;
len = length(str);
if (len == 0)
    return
end

depth = 0;
maxdepth = 0;
for i = 1:len
    if (str(i) == '[')
        depth = depth + 1;
        if (depth > maxdepth)
            maxdepth = depth;
        end
    elseif (str(i) == ']')
        depth = depth - 1;
    end
end
if (depth ~= 0 || maxdepth == 0)
    return
end

elem_counts = zeros(1, maxdepth);
current_counts = zeros(1, maxdepth);
first_at_depth = true(1, maxdepth);
depth = 0;

for i = 1:len
    c = str(i);
    if (c == '[')
        depth = depth + 1;
        current_counts(depth) = 1;
    elseif (c == ']')
        if (first_at_depth(depth))
            elem_counts(depth) = current_counts(depth);
            first_at_depth(depth) = false;
        elseif (elem_counts(depth) ~= current_counts(depth))
            return
        end
        depth = depth - 1;
    elseif (c == ',' && depth > 0)
        current_counts(depth) = current_counts(depth) + 1;
    end
end

dims = elem_counts(1:maxdepth);
isvalid = all(dims > 0);

%% =========================================================================
function result = yaml_simplify_cell(cellarray)
result = cellarray;
if (isempty(cellarray))
    return
end
n = length(cellarray);

allscalar = true;
for i = 1:n
    if (~isnumeric(cellarray{i}) || numel(cellarray{i}) ~= 1)
        allscalar = false;
        break
    end
end
if (allscalar)
    result = [cellarray{:}];
    return
end

allnumvec = true;
firstLen = 0;
for i = 1:n
    c = cellarray{i};
    if (~isnumeric(c) || ~isvector(c) || isempty(c))
        allnumvec = false;
        break
    end
    if (i == 1)
        firstLen = numel(c);
    elseif (numel(c) ~= firstLen)
        allnumvec = false;
        break
    end
end
if (allnumvec && firstLen > 0)
    result = zeros(n, firstLen);
    for i = 1:n
        result(i, :) = cellarray{i}(:)';
    end
    return
end

allstruct = true;
for i = 1:n
    if (~isstruct(cellarray{i}))
        allstruct = false;
        break
    end
end
if (allstruct && n > 0)
    fn1 = sort(fieldnames(cellarray{1}));
    same = true;
    for i = 2:n
        if (~isequal(fn1, sort(fieldnames(cellarray{i}))))
            same = false;
            break
        end
    end
    if (same)
        result = [cellarray{:}];
    end
end
