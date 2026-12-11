function output = saveyaml(rootname, obj, varargin)
%
% yaml=saveyaml(obj)
%    or
% yaml=saveyaml(rootname,obj,filename)
% yaml=saveyaml(rootname,obj,opt)
% yaml=saveyaml(rootname,obj,'param1',value1,'param2',value2,...)
%
% convert a MATLAB object (cell, struct or array) into YAML format
%
% author: Qianqian Fang (q.fang <at> neu.edu)
% created on 2025/01/01
%
% input:
%      rootname: the name of the root-object, when set to '', the root name
%           is ignored, however, when opt.ForceRootName is set to 1,
%           the MATLAB variable name will be used as the root name.
%      obj: a MATLAB object (array, cell, cell array, struct, struct array).
%      filename: a string for the file name to save the output YAML data.
%      opt: a struct for additional options, ignore to use default values.
%           Backend ['auto'|'mex'|'m']: 'auto' uses the compiled jdai MEX
%                         backend (from the jdai library) when it is on the
%                         path, and falls back to the .m code for options it
%                         does not handle; 'mex' requires jdai; 'm' never uses it
%
% output:
%      yaml: a string in YAML format
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

if (nargin == 1)
    varname = inputname(1);
    obj = rootname;
    rootname = varname;
else
    varname = inputname(2);
end

if (length(varargin) == 1 && (ischar(varargin{1}) || isa(varargin{1}, 'string')))
    opt = struct('filename', varargin{1});
else
    opt = varargin2struct(varargin{:});
end

% the compiled backend (the jdai MEX file, from the jdai library) when it is on the path: the same values,
% much faster; options and values it does not handle, and any error, fall back to the code below
backend = lower(jsonopt('Backend', 'auto', opt));
if (~strcmp(backend, 'm') && exist('jdai_mex', 'file') == 3 && ischar(jsonopt('FileName', '', opt)))
    try
        mexroot = rootname;
        if (isempty(mexroot) && jsonopt('ForceRootName', 0, opt) && ~isstruct(obj) && ~iscell(obj))
            mexroot = varname;
        end
        mexopt = opt;
        if (isempty(jsonopt('FloatFormat', '', opt)))
            mexopt.FloatFormat = '%.10g';   % saveyaml's default (savejson's is '%.16g')
        end
        if (nargout > 0 || isempty(jsonopt('FileName', '', opt)))
            output = jdai.saveyaml(mexroot, obj, mexopt);
        else
            jdai.saveyaml(mexroot, obj, mexopt);
        end
        return
    catch err
        if (strcmp(backend, 'mex'))
            rethrow(err);
        end
    end
end

opt.isoctave = isoctavemesh;
opt.indent = jsonopt('Indent', 2, opt);
opt.flowstyle = jsonopt('FlowStyle', 0, opt);
opt.multidocument = jsonopt('MultiDocument', 0, opt);
opt.floatformat = jsonopt('FloatFormat', '%.10g', opt);
opt.intformat = jsonopt('IntFormat', '%.0f', opt);
opt.parselogical = jsonopt('ParseLogical', 1, opt);
opt.singletarray = jsonopt('SingletArray', 0, opt);
opt.unpackhex = jsonopt('UnpackHex', 1, opt);
opt.indent_base = repmat(' ', 1, opt.indent);
opt.pads_ = cell(1, 4097);                % (the indentation strings: made once)
for k = 0:4096
    opt.pads_{k + 1} = char(32 * ones(1, k));
end

% Define strjoin_ for compatibility with older MATLAB/Octave
opt.strjoin_ = @joinlines_;              % (strjoin is an M-file, and not in older MATLAB)

rootisarray = 0;
rootlevel = 0;
forceroot = jsonopt('ForceRootName', 0, opt);

if (jsonopt('PreEncode', 1, opt) && needsjd_(obj, opt))
    obj = jdataencode(obj, 'Base64', 1, 'UseArrayZipSize', 0, opt);
end

if ((isnumeric(obj) || islogical(obj) || ischar(obj) || isstruct(obj) || ...
     iscell(obj) || isobject(obj)) && isempty(rootname) && forceroot == 0)
    rootisarray = 1;
else
    if (isempty(rootname))
        rootname = varname;
    end
end

if ((isstruct(obj) || iscell(obj)) && isempty(rootname) && forceroot)
    rootname = 'root';
end

% Handle multi-document YAML
if (opt.multidocument && iscell(obj))
    yamldocs = cell(1, numel(obj));
    for i = 1:numel(obj)
        yamldocs{i} = obj2yaml('', obj{i}, rootlevel, opt);
    end
    yaml = ['---', sprintf('\n'), opt.strjoin_(yamldocs, [sprintf('\n'), '---', sprintf('\n')])];
else
    yaml = obj2yaml(rootname, obj, rootlevel, opt);
end

% Save to file if FileName is set
filename = jsonopt('FileName', '', opt);
if (~isempty(filename))
    encoding = jsonopt('Encoding', '', opt);
    endian = jsonopt('Endian', 'n', opt);
    if (isempty(encoding))
        fid = fopen(filename, 'wt', endian);
    else
        fid = fopen(filename, 'wt', endian, encoding);
    end
    fwrite(fid, yaml, 'char');
    fclose(fid);
end

if (nargout > 0 || isempty(filename))
    output = yaml;
end

%% -------------------------------------------------------------------------
function txt = obj2yaml(name, item, level, opt)

if (iscell(item) || (isa(item, 'string') && numel(item) > 1))
    txt = cell2yaml(name, item, level, opt);
elseif (isstruct(item))
    txt = struct2yaml(name, item, level, opt);
elseif (isnumeric(item) || islogical(item))
    txt = mat2yaml(name, item, level, opt);
elseif (ischar(item))
    txt = str2yaml(name, item, level, opt);
elseif (isa(item, 'function_handle'))
    txt = struct2yaml(name, functions(item), level, opt);
elseif (isa(item, 'containers.Map') || isa(item, 'dictionary'))
    txt = map2yaml(name, item, level, opt);
elseif (isa(item, 'categorical'))
    txt = cell2yaml(name, cellstr(item), level, opt);
elseif (isa(item, 'jdict'))  % its data (as savejson writes it), not the object's properties
    txt = obj2yaml(name, item.v(), level, opt);
elseif (isobject(item))
    txt = matlabobject2yaml(name, item, level, opt);
else
    txt = any2yaml(name, item, level, opt);
end

%% -------------------------------------------------------------------------
function txt = cell2yaml(name, item, level, opt)
if (~iscell(item) && ~isa(item, 'string'))
    error('input is not a cell or string array');
end

len = numel(item);
indent_str = opt.pads_{level * opt.indent + 1};
nl = sprintf('\n');

if (len == 0)
    if (~isempty(name))
        txt = [indent_str, dvn_(name, opt), ': []'];
    else
        txt = [indent_str, '[]'];
    end
    return
end

listlevel = level;
if (~isempty(name))
    listlevel = level + 1;
end
listindent = opt.pads_{listlevel * opt.indent + 1};

lines = {};
if (~isempty(name))
    lines{end + 1} = [indent_str, dvn_(name, opt), ':'];
end

% (the items' texts column-wise when there are many: see coltexts_; and when no line of them
% has blanks that strtrim would drop, each re-indented at once: "- " before the first line, two
% more spaces before the others)
pre = {};
if (len >= 1 && iscell(item))
    F = coltexts_(reshape(item, 1, []), listlevel, opt, '');
    pre = joincols_(F);
    if (cleanlines_(pre))
        pre = regexprep(regexprep(pre, '^ +', ''), '\n', [nl, '  ']);
        X = [repmat({[listindent, '- ']}, 1, len); pre];
        lines = [lines, joincols_(X)];
        txt = opt.strjoin_(lines, nl);
        return
    end
end
for i = 1:len
    if (~isempty(pre))
        lineitem = pre{i};
    else
        lineitem = obj2yaml('', item{i}, listlevel, opt);
    end
    if (any(lineitem == 10))
        itemlines = regexp(lineitem, '\r?\n', 'split');
    else
        itemlines = {lineitem};         % (one line: nothing to split)
    end

    firstline = strtrim(itemlines{1});
    if isempty(firstline)
        lines{end + 1} = [listindent, '-'];
    else
        lines{end + 1} = [listindent, '- ', firstline];
    end

    for j = 2:length(itemlines)
        origline = itemlines{j};
        if ~isempty(origline)
            stripped = strtrim(origline);
            if ~isempty(stripped)
                origspaces = length(origline) - length(stripped);
                newspaces = origspaces + 2;
                lines{end + 1} = [opt.pads_{newspaces + 1}, stripped];
            end
        end
    end
end

txt = opt.strjoin_(lines, nl);

%% -------------------------------------------------------------------------
function txt = struct2yaml(name, item, level, opt)
if (~isstruct(item))
    error('input is not a struct');
end

len = numel(item);
indent_str = opt.pads_{level * opt.indent + 1};
nl = sprintf('\n');

if (isempty(item))
    if (~isempty(name))
        txt = [indent_str, dvn_(name, opt), ': {}'];
    else
        txt = [indent_str, '{}'];
    end
    return
end

if (len > 1)
    % Array of structs - represent as list
    if (~isempty(name))
        header = [indent_str, dvn_(name, opt), ':'];
        listindent = (level + 1) * opt.indent;
    else
        header = '';
        listindent = level * opt.indent;
    end

    listpad = opt.pads_{listindent + 1};

    names = fieldnames(item(1));
    numfields = length(names);

    lines = {};
    if ~isempty(header)
        lines{end + 1} = header;
    end

    for i = 1:len
        if (numfields == 0)  % structs without fields: empty mappings
            lines{end + 1} = [listpad, '- {}'];
            continue
        end
        % First field with list marker
        firstfieldname = names{1};
        firstval = item(i).(firstfieldname);
        firstlevel = (listindent / opt.indent) + 1;
        [firstvalstr, iscomplex] = formatFieldValue(firstval, firstlevel, opt);

        if iscomplex
            % Complex value needs to go on next line
            lines{end + 1} = [listpad, '- ', firstfieldname, ':'];
            % Add the complex value lines with proper indentation
            lines{end + 1} = firstvalstr;
        else
            lines{end + 1} = [listpad, '- ', firstfieldname, ': ', firstvalstr];
        end

        % Remaining fields
        fieldpad = opt.pads_{listindent + 2 + 1};  % under the first key, after '- ' (not one indent further)
        for e = 2:numfields
            fieldname = names{e};
            fieldval = item(i).(fieldname);
            fieldlevel = (listindent / opt.indent) + 2;
            [fieldvalstr, iscomplex] = formatFieldValue(fieldval, fieldlevel, opt);

            if iscomplex
                lines{end + 1} = [fieldpad, fieldname, ':'];
                lines{end + 1} = fieldvalstr;
            else
                lines{end + 1} = [fieldpad, fieldname, ': ', fieldvalstr];
            end
        end
    end
    txt = opt.strjoin_(lines, nl);
else
    % Single struct
    names = fieldnames(item);
    numfields = length(names);
    if (~isempty(name))
        lines = cell(1, numfields + 1);
        lines{1} = [indent_str, dvn_(name, opt), ':'];
        for e = 1:numfields
            lines{e + 1} = obj2yaml(names{e}, item.(names{e}), level + 1, opt);
        end
        txt = opt.strjoin_(lines, nl);
    else
        lines = cell(1, numfields);
        for e = 1:numfields
            lines{e} = obj2yaml(names{e}, item.(names{e}), level, opt);
        end
        txt = opt.strjoin_(lines, nl);
    end
end

%% -------------------------------------------------------------------------
function [valstr, iscomplex] = formatFieldValue(val, level, opt)
% Format a field value, returning whether it's complex (needs own line)
% level is the indentation level (not spaces, but level number)
iscomplex = false;

if isempty(val)
    if iscell(val)
        valstr = '[]';
    elseif isstruct(val)
        valstr = '{}';
    elseif ischar(val)
        valstr = '""';  % Empty string
    else
        valstr = 'null';
    end
elseif isstruct(val)
    if numel(val) >= 1
        % Struct or struct array - complex, needs its own lines
        iscomplex = true;
        valstr = obj2yaml('', val, level, opt);
    else
        valstr = '{}';
    end
elseif iscell(val)
    if numel(val) == 0
        valstr = '[]';
    else
        % Non-empty cell - complex
        iscomplex = true;
        valstr = obj2yaml('', val, level, opt);
    end
elseif isnumeric(val) || islogical(val)
    if numel(val) == 0
        valstr = 'null';
    elseif numel(val) == 1
        valstr = formatScalar(val, opt);
    else
        % Array - use flow style
        valstr = formatFlowArray(val, opt);
    end
elseif ischar(val)
    valstr = formatString(val);
else
    valstr = 'null';
end

%% -------------------------------------------------------------------------
function valstr = formatScalar(val, opt)
if islogical(val) && opt.parselogical
    if val
        valstr = 'true';
    else
        valstr = 'false';
    end
elseif isinf(val)
    if val > 0
        valstr = '.inf';
    else
        valstr = '-.inf';
    end
elseif isnan(val)
    valstr = '.nan';
elseif isinteger(val)
    valstr = sprintf(opt.intformat, val);
else
    valstr = sprintf(opt.floatformat, val);
end

%% -------------------------------------------------------------------------
function valstr = formatFlowArray(val, opt)
% Format numeric array in flow style [a, b, c]
if isinteger(val)
    fmtstr = opt.intformat;
else
    fmtstr = opt.floatformat;
end

if isvector(val)
    vals = cell(1, numel(val));
    for i = 1:numel(val)
        vals{i} = sprintf(fmtstr, val(i));
    end
    valstr = ['[', opt.strjoin_(vals, ', '), ']'];
else
    % Matrix - format as nested arrays
    rows = cell(1, size(val, 1));
    for i = 1:size(val, 1)
        rowvals = cell(1, size(val, 2));
        for j = 1:size(val, 2)
            rowvals{j} = sprintf(fmtstr, val(i, j));
        end
        rows{i} = ['[', opt.strjoin_(rowvals, ', '), ']'];
    end
    valstr = ['[', opt.strjoin_(rows, ', '), ']'];
end

%% -------------------------------------------------------------------------
function valstr = formatString(str)
str = strtrim(str);

% Handle empty string explicitly
if isempty(str)
    valstr = '""';
    return
end

% Check for newlines - must always quote and escape
if any(str == char(10)) || any(str == char(13))
    valstr = ['"', escapeyamlstring(str), '"'];
    return
end

need_quotes = false;
c1 = str(1);
if c1 == '[' || c1 == '{' || c1 == '>' || c1 == '|' || c1 == '!' || ...
   c1 == '&' || c1 == '*' || c1 == '''' || c1 == '"'
    need_quotes = true;
elseif (c1 == '-' || c1 == '?') && length(str) == 1
    need_quotes = true;   % a lone - or ? is a YAML indicator (a list entry, a complex key)
elseif c1 == '@' || c1 == '`' || c1 == '%'
    need_quotes = true;   % reserved indicators: no plain scalar starts with them
elseif any(str == ' ' | str == ':' | str == '#' | str == '[' | str == ']' | ...
           str == '{' | str == '}' | str == ',' | str == '"' | str == '''')
    need_quotes = true;
else
    strl = lower(str);
    if strcmp(strl, 'true') || strcmp(strl, 'false') || strcmp(strl, 'null') || ...
       strcmp(strl, 'yes') || strcmp(strl, 'no') || strcmp(strl, 'on') || strcmp(strl, 'off')
        need_quotes = true;
    elseif lookslikenumber(str)
        need_quotes = true;
    end
end

if need_quotes
    valstr = ['"', escapeyamlstring(str), '"'];
else
    valstr = str;
end

%% -------------------------------------------------------------------------
function txt = map2yaml(name, item, level, opt)
itemtype = isa(item, 'containers.Map');
if (isa(item, 'dictionary'))
    itemtype = 2;
end
if (itemtype == 0)
    error('input is not a containers.Map or dictionary class');
end

names = keys(item);
val = values(item);

if (~iscell(names))
    names = num2cell(names);
end
if (~iscell(val))
    val = num2cell(val);
end

indent_str = opt.pads_{level * opt.indent + 1};
nl = sprintf('\n');

if (isempty(item))
    if (~isempty(name))
        txt = [indent_str, name, ': {}'];
    else
        txt = [indent_str, '{}'];
    end
    return
end

numkeys = length(names);
if (~isempty(name))
    lines = cell(1, numkeys + 1);
    lines{1} = [indent_str, dvn_(name, opt), ':'];
    for i = 1:numkeys
        if (ischar(names{i}))
            lines{i + 1} = obj2yaml(names{i}, val{i}, level + 1, opt);
        else
            lines{i + 1} = obj2yaml(num2str(names{i}), val{i}, level + 1, opt);
        end
    end
    txt = opt.strjoin_(lines, nl);
else
    lines = cell(1, numkeys);
    for i = 1:numkeys
        if (ischar(names{i}))
            lines{i} = obj2yaml(names{i}, val{i}, level, opt);
        else
            lines{i} = obj2yaml(num2str(names{i}), val{i}, level, opt);
        end
    end
    txt = opt.strjoin_(lines, nl);
end

%% -------------------------------------------------------------------------
function txt = str2yaml(name, item, level, opt)
if (~ischar(item))
    error('input is not a string');
end

indent_str = opt.pads_{level * opt.indent + 1};
nl = sprintf('\n');

nrows = size(item, 1);
if (nrows > 1)
    indent2 = [indent_str, opt.pads_{opt.indent + 1}];
    if (~isempty(name))
        lines = cell(1, nrows + 1);
        lines{1} = [indent_str, dvn_(name, opt), ': |'];
        for i = 1:nrows
            lines{i + 1} = [indent2, strtrim(item(i, :))];
        end
        txt = opt.strjoin_(lines, nl);
    else
        lines = cell(1, nrows + 1);
        lines{1} = [indent_str, '|'];
        for i = 1:nrows
            lines{i + 1} = [indent2, strtrim(item(i, :))];
        end
        txt = opt.strjoin_(lines, nl);
    end
else
    item = strtrim(item);

    % Handle empty string
    if isempty(item)
        if (~isempty(name))
            txt = [indent_str, dvn_(name, opt), ': ""'];
        else
            txt = [indent_str, '""'];
        end
        return
    end
    need_quotes = false;
    if ~isempty(item)
        c1 = item(1);
        if c1 == '[' || c1 == '{' || c1 == '>' || c1 == '|' || c1 == '!' || c1 == '&' || c1 == '*'
            need_quotes = true;
        elseif (c1 == '-' || c1 == '?') && length(item) == 1
            need_quotes = true;   % a lone - or ? is a YAML indicator (a list entry, a complex key)
        elseif c1 == '`'
            need_quotes = true;   % a reserved indicator (@ and % are quoted below)
        elseif any(item == ' ')
            need_quotes = true;
        elseif any(item == ':' | item == '#' | item == '[' | item == ']' | ...
                   item == '{' | item == '}' | item == ',' | item == '&' | ...
                   item == '*' | item == '!' | item == '|' | item == '>' | ...
                   item == '''' | item == '"' | item == '%' | item == '@' | ...
                   item == 10 | item == 13 | item == 9)
            need_quotes = true;
        else
            iteml = lower(item);
            if strcmp(iteml, 'true') || strcmp(iteml, 'false') || strcmp(iteml, 'null') || ...
               strcmp(iteml, 'yes') || strcmp(iteml, 'no') || strcmp(iteml, 'on') || strcmp(iteml, 'off')
                need_quotes = true;
            elseif lookslikenumber(item)
                need_quotes = true;
            end
        end
    end

    if (need_quotes)
        item = escapeyamlstring(item);
        item = ['"', item, '"'];
    end

    if (~isempty(name))
        txt = [indent_str, dvn_(name, opt), ': ', item];
    else
        txt = [indent_str, item];
    end
end

%% -------------------------------------------------------------------------
function tf = lookslikenumber(s)
if isempty(s)
    tf = false;
    return
end

c = s(1);
if ~((c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.' || c == 'i' || c == 'I' || c == 'n' || c == 'N')
    tf = false;
    return
end

len = length(s);
if len <= 4
    sl = lower(s);
    if strcmp(sl, '.inf') || strcmp(sl, '.nan') || strcmp(sl, 'inf') || strcmp(sl, 'nan')
        tf = true;
        return
    end
end
if len <= 5
    sl = lower(s);
    if strcmp(sl, '-.inf') || strcmp(sl, '+.inf') || strcmp(sl, '-inf') || strcmp(sl, '+inf')
        tf = true;
        return
    end
end

numpattern = '^[+-]?((\d+\.?\d*|\d*\.\d+)([eE][+-]?\d+)?|0[xX][0-9a-fA-F]+)$';
tf = ~isempty(regexp(s, numpattern, 'once'));

%% -------------------------------------------------------------------------
function txt = mat2yaml(name, item, level, opt)
if (~isnumeric(item) && ~islogical(item))
    error('input is not an array');
end

indent_str = opt.pads_{level * opt.indent + 1};
nl = sprintf('\n');

if (isempty(item))
    emptyasnull = jsonopt('EmptyArrayAsNull', 0, opt);
    if (emptyasnull)
        valstr = 'null';
    else
        valstr = '[]';
    end

    if (~isempty(name))
        txt = [indent_str, dvn_(name, opt), ': ', valstr];
    else
        txt = [indent_str, valstr];
    end
    return
end

if (islogical(item) && opt.parselogical)
    if (numel(item) == 1)
        if (item)
            valstr = 'true';
        else
            valstr = 'false';
        end
        if (~isempty(name))
            txt = [indent_str, dvn_(name, opt), ': ', valstr];
        else
            txt = [indent_str, valstr];
        end
        return
    end
end

if (numel(item) == 1)
    if (isinf(item))
        if (item > 0)
            valstr = '.inf';
        else
            valstr = '-.inf';
        end
    elseif (isnan(item))
        valstr = '.nan';
    elseif (isinteger(item))
        valstr = sprintf(opt.intformat, item);
    else
        valstr = sprintf(opt.floatformat, item);
    end

    if (~isempty(name))
        txt = [indent_str, dvn_(name, opt), ': ', valstr];
    else
        txt = [indent_str, valstr];
    end
    return
end

if (isinteger(item))
    fmtstr = opt.intformat;
else
    fmtstr = opt.floatformat;
end
fmtstr_sep = [fmtstr, ', '];

if (isvector(item))
    if (size(item, 1) == 1)
        % Row vector - use flow style
        if length(item) > 1
            valstr = ['[', sprintf(fmtstr_sep, item(1:end - 1)), sprintf(fmtstr, item(end)), ']'];
        else
            valstr = ['[', sprintf(fmtstr, item(1)), ']'];
        end

        if (~isempty(name))
            txt = [indent_str, dvn_(name, opt), ': ', valstr];
        else
            txt = [indent_str, valstr];
        end
    elseif (isreal(item) && numel(strfind(fmtstr, '%')) == 1)
        % Column vector - use list style (all lines by one sprintf)
        if (~isempty(name))
            hdr = [indent_str, dvn_(name, opt), ':', nl];
            nextpad = opt.pads_{(level + 1) * opt.indent + 1};
        else
            hdr = '';
            nextpad = opt.pads_{level * opt.indent + 1};
        end
        txt = sprintf([nextpad, '- [', fmtstr, ']', nl], item);
        txt = [hdr, txt(1:end - 1)];
    else
        % Column vector - use list style
        n = length(item);
        if (~isempty(name))
            lines = cell(1, n + 1);
            lines{1} = [indent_str, dvn_(name, opt), ':'];
            nextpad = opt.pads_{(level + 1) * opt.indent + 1};
            for i = 1:n
                lines{i + 1} = [nextpad, '- [', sprintf(fmtstr, item(i)), ']'];
            end
        else
            lines = cell(1, n);
            nextpad = opt.pads_{level * opt.indent + 1};
            for i = 1:n
                lines{i} = [nextpad, '- [', sprintf(fmtstr, item(i)), ']'];
            end
        end
        txt = opt.strjoin_(lines, nl);
    end
elseif (ndims(item) == 2 && isreal(item) && numel(strfind(fmtstr, '%')) == 1)
    % a matrix: a "- [a, b, ...]" line a row, all by one sprintf over the rows
    ncols = size(item, 2);
    if (~isempty(name))
        hdr = [indent_str, dvn_(name, opt), ':', nl];
        nextpad = opt.pads_{(level + 1) * opt.indent + 1};
    else
        hdr = '';
        nextpad = opt.pads_{level * opt.indent + 1};
    end
    txt = sprintf([nextpad, '- [', repmat(fmtstr_sep, 1, ncols - 1), fmtstr, ']', nl], item.');
    txt = [hdr, txt(1:end - 1)];
else
    nrows = size(item, 1);
    ncols = size(item, 2);
    if (~isempty(name))
        lines = cell(1, nrows + 1);
        lines{1} = [indent_str, dvn_(name, opt), ':'];
        nextpad = opt.pads_{(level + 1) * opt.indent + 1};
        for i = 1:nrows
            row = item(i, :);
            if ncols > 1
                rowstr = ['[', sprintf(fmtstr_sep, row(1:end - 1)), sprintf(fmtstr, row(end)), ']'];
            else
                rowstr = ['[', sprintf(fmtstr, row(1)), ']'];
            end
            lines{i + 1} = [nextpad, '- ', rowstr];
        end
    else
        lines = cell(1, nrows);
        nextpad = opt.pads_{level * opt.indent + 1};
        for i = 1:nrows
            row = item(i, :);
            if ncols > 1
                rowstr = ['[', sprintf(fmtstr_sep, row(1:end - 1)), sprintf(fmtstr, row(end)), ']'];
            else
                rowstr = ['[', sprintf(fmtstr, row(1)), ']'];
            end
            lines{i} = [nextpad, '- ', rowstr];
        end
    end
    txt = opt.strjoin_(lines, nl);
end

%% -------------------------------------------------------------------------
function txt = matlabobject2yaml(name, item, level, opt)
try
    if numel(item) == 0
        st = struct();
    else
        propertynames = properties(item);
        for p = 1:numel(propertynames)
            for o = numel(item):-1:1
                st(o).(propertynames{p}) = item(o).(propertynames{p});
            end
        end
    end
    txt = struct2yaml(name, st, level, opt);
catch
    txt = any2yaml(name, item, level, opt);
end

%% -------------------------------------------------------------------------
function txt = any2yaml(name, item, level, opt)
indent_str = opt.pads_{level * opt.indent + 1};
txt = [indent_str, name, ': "unsupported type: ', class(item), '"'];

%% -------------------------------------------------------------------------
function newstr = escapeyamlstring(str)
newstr = str;
if (isempty(str))
    return
end

bytes = uint8(str);
if ~any(bytes == 92 | bytes == 34 | bytes < 32)
    return
end

newstr = strrep(newstr, '\', '\\');
newstr = strrep(newstr, '"', '\"');
newstr = strrep(newstr, sprintf('\n'), '\n');
newstr = strrep(newstr, sprintf('\r'), '\r');
newstr = strrep(newstr, sprintf('\t'), '\t');

%% -------------------------------------------------------------------------
function s = joinlines_(c, d)
% strjoin(c, d), for a row cell of char rows
if (isempty(c))
    s = '';
    return
end
c = reshape(c, 1, []);
c(2, :) = {d};
c{2, end} = '';
s = [c{:}];

%% -------------------------------------------------------------------------
function name = dvn_(name, opt)
% decodevarname, for the names that may hold an encoded character (0x..)
if (~isempty(strfind(name, '0x')))
    name = decodevarname(name, opt.unpackhex);
end

%% -------------------------------------------------------------------------
function tf = needsjd_(x, opt)
% whether jdataencode would change x: only for what is not a plain value (an N-D, complex,
% sparse array, a map, a table, an object, ...); checked a level of the tree at a time, all
% values of the level together. With compression: always
tf = true;
if (jsonopt('AnnotateArray', 0, opt) || jsonopt('UseArrayShape', 0, opt) || jsonopt('NestArray', 0, opt) || ...
    ~isempty(jsonopt('Compression', '', opt)))
    return
end
L = {x};
while (~isempty(L))
    isch = cellfun('isclass', L, 'char');
    isce = cellfun('isclass', L, 'cell');
    isst = cellfun('isclass', L, 'struct');
    isnum = cellfun('islogical', L);
    for cls = {'double', 'single', 'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32', 'int64', 'uint64'}
        isnum = isnum | cellfun('isclass', L, cls{1});
    end
    if (~all(isch | isce | isst | isnum))
        return                          % a map, a table, an object, a string array, ...
    end
    if (any(isch) && any(cellfun('ndims', L(isch)) > 2))
        return                          % an N-D char array
    end
    if (any(isnum))
        v = L(isnum);
        if (any(cellfun('ndims', v) > 2) || ~all(cellfun('isreal', v)))
            return
        end
        if (any(cellfun(@issparse, v(cellfun('isclass', v, 'double') | cellfun('islogical', v)))))
            return
        end
    end
    if (~any(isce | isst))
        break
    end
    one = isst & cellfun('prodofsize', L) == 1;  % (scalar structs: struct2cell gives a column)
    kids = [cellfun(@(c) reshape(c, [], 1), L(isce), 'UniformOutput', false); ...
            cellfun(@struct2cell, L(one), 'UniformOutput', false); ...
            cellfun(@(s) reshape(struct2cell(s(:)), [], 1), L(isst & ~one), 'UniformOutput', false)];
    L = vertcat(kids{:});
end
tf = false;

%% -------------------------------------------------------------------------
function ok = cleanlines_(t)
% whether every line of the texts t is non-empty, starts with spaces then a non-blank and ends
% with a non-blank (so strtrim takes the leading spaces only)
ok = false;
if (isempty(t))
    return
end
X = [t; repmat({char(10)}, 1, numel(t))];
T = double([X{:}]);
% (strtrim's blanks: Octave's char holds UTF-8 bytes, ASCII blanks only; MATLAB's, Unicode ones)
W = (T == 0 | (T >= 9 & T <= 13) | T == 32);
if (~exist('OCTAVE_VERSION', 'builtin'))
    W = W | T == 133 | T == 160 | T == 5760 | (T >= 8192 & T <= 8202) | T == 8232 | T == 8233 | ...
        T == 8239 | T == 8287 | T == 12288;
end
nlp = find(T == 10);
if (any(T == 13) || any(W(max(nlp - 1, 1)) & nlp > 1) || T(1) == 10)
    return                              % (a line ending in a blank, an empty line, a "\r")
end
% each line's first character after its leading spaces
st = [1, nlp(1:end - 1) + 1];
k = [find(T ~= 32), numel(T) + 1];
fc = k(cumsum([true, T(1:end - 1) ~= 32]));
fc = fc(st);
ok = all(fc <= numel(T)) && ~any(W(fc));

%% -------------------------------------------------------------------------
function F = coltexts_(c, level, opt, fname)
% obj2yaml(fname, c{k}, level, opt) of each value of c (a row cell), as fragments: column k of
% F joined is the text of c{k}. One-line strings and scalars at once, scalar structs grouped by
% their fields (structtexts_), the rest one by one
n = numel(c);
parts = {};                             % {columns, fragment rows}
done = false(1, n);
indent_str = opt.pads_{level * opt.indent + 1};
if (isempty(fname))
    pre = indent_str;
else
    pre = [indent_str, dvn_(fname, opt), ': '];
end
np = cellfun('prodofsize', c);
% one-line strings (str2yaml): trimmed, quoted when YAML would read them otherwise
j = find(cellfun('isclass', c, 'char') & cellfun('size', c, 1) <= 1 & cellfun('ndims', c) == 2);
if (~isempty(j))
    items = strtrim(c(j));
    len = cellfun('length', items);
    % (over all their characters at once: which hold a character YAML reads specially, which
    % need escapes, their first characters)
    g = [items{:}];
    e = cumsum(len);
    b0 = e - len;
    nz = len > 0;
    cs = cumsum([0, ismember(g, [' :#[]{},&*!|>''"%@', char([10 13 9])])]);
    hassp = (cs(e + 1) - cs(b0 + 1)) > 0;
    cs = cumsum([0, g == '\' | g == '"' | double(g) < 32]);
    hasesc = (cs(e + 1) - cs(b0 + 1)) > 0;
    f1 = char(zeros(1, numel(items)));
    f1(nz) = g(b0(nz) + 1);
    q = nz & (ismember(f1, '[{>|!&*`') | (len == 1 & ismember(f1, '-?')) | hassp);
    k = find(~q & len > 0);
    if (~isempty(k))
        lw = lower(items(k));
        w = ismember(lw, {'true', 'false', 'null', 'yes', 'no', 'on', 'off'});
        f1 = f1(k);
        num = ismember(f1, '0123456789+-.iInN') & (ismember(lw, {'.inf', '.nan', 'inf', 'nan', '-.inf', '+.inf', '-inf', '+inf'}) | ...
                                                   ~cellfun('isempty', regexp(items(k), '^[+-]?((\d+\.?\d*|\d*\.\d+)([eE][+-]?\d+)?|0[xX][0-9a-fA-F]+)$', 'once')));
        q(k) = w | num;
    end
    q = q & len > 0;
    m = numel(j);
    R = [repmat({pre}, 1, m); cell(1, m); items; cell(1, m)];
    R(2, :) = {''};
    R(4, :) = {''};
    if (any(q))
        qi = find(q);
        esc = hasesc(qi);
        if (any(esc))
            R(3, qi(esc)) = cellfun(@escapeyamlstring, items(qi(esc)), 'UniformOutput', false);
        end
        R(2, qi) = {'"'};
        R(4, qi) = {'"'};
    end
    R(3, len == 0) = {'""'};
    parts(end + 1, :) = {j, R};
    done(j) = true;
end
% scalars (mat2yaml): true/false, .inf, -.inf, .nan, or the number in its format
if (opt.parselogical)
    j = find(cellfun('islogical', c) & np == 1);
    j = j(~cellfun(@issparse, c(j)));
    if (~isempty(j))
        v = [c{j}];
        x = repmat({'false'}, 1, numel(j));
        x(v) = {'true'};
        parts(end + 1, :) = {j, [repmat({pre}, 1, numel(j)); x]};
        done(j) = true;
    end
end
cls = {'double', 'single', 'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32'};
for qc = 1:numel(cls)
    j = find(cellfun('isclass', c, cls{qc}) & np == 1 & ~done);
    if (isempty(j))
        continue
    end
    j = j(cellfun('isreal', c(j)));
    if (qc == 1)
        j = j(~cellfun(@issparse, c(j)));
    end
    if (qc <= 2)
        fmt = opt.floatformat;
    else
        fmt = opt.intformat;
    end
    if (isempty(j) || numel(strfind(fmt, '%')) ~= 1 || any(fmt == '\') || any(fmt == 10))
        continue                        % (one value a format, its texts split at line breaks)
    end
    x = double([c{j}]);
    v = cell(1, numel(j));
    fin = isfinite(x);
    v(isinf(x) & x > 0) = {'.inf'};
    v(isinf(x) & x < 0) = {'-.inf'};
    v(isnan(x)) = {'.nan'};
    if (any(fin))
        str = sprintf([fmt '\n'], x(fin));  % (not char(0): older MATLAB ends a format there)
        z = find(str == 10);
        v(fin) = mat2cell(str(str ~= 10), 1, diff([0, z]) - 1);
    end
    parts(end + 1, :) = {j, [repmat({pre}, 1, numel(j)); v]};
    done(j) = true;
end
% scalar structs
j = find(cellfun('isclass', c, 'struct') & np == 1 & ~done);
if (~isempty(j))
    parts(end + 1, :) = {j, structtexts_(c(j), level, opt, fname)};
    done(j) = true;
end
j = find(~done);
if (~isempty(j))
    x = cell(1, numel(j));
    for k = 1:numel(j)
        x{k} = obj2yaml(fname, c{j(k)}, level, opt);
    end
    parts(end + 1, :) = {j, x};
end
% all in one fragment matrix ('' below the shorter columns)
rows = 1;
for k = 1:size(parts, 1)
    rows = max(rows, size(parts{k, 2}, 1));
end
F = repmat({''}, rows, n);
for k = 1:size(parts, 1)
    F(1:size(parts{k, 2}, 1), parts{k, 1}) = parts{k, 2};
end

%% -------------------------------------------------------------------------
function X = structtexts_(S, level, opt, fname)
% obj2yaml(fname, S{k}, level, opt) of scalar structs (struct2yaml, one struct), as fragments
% (one row: a text each): grouped by their field names, each group a field at a time over its
% structs (coltexts_' fragments), then joined
n = numel(S);
nl = char(10);
F = cellfun(@fieldnames, S, 'UniformOutput', false);
key = cellfun(@(f) sprintf('%s,', f{:}), F, 'UniformOutput', false);
[~, ~, g] = unique(key);
flevel = level + ~isempty(fname);
X = cell(1, n);
for gi = 1:max(g)
    idx = find(g == gi);
    fn = F{idx(1)};
    m = numel(idx);
    nf = numel(fn);
    C = reshape(struct2cell([S{idx}]), nf, m);
    B = cell(0, m);
    if (~isempty(fname))
        B(1, :) = {[opt.pads_{level * opt.indent + 1}, dvn_(fname, opt), ':']};
    end
    for f = 1:nf
        if (~isempty(B))
            B(end + 1, :) = {nl}; %#ok<AGROW>
        end
        B = [B; coltexts_(C(f, :), flevel, opt, fn{f})]; %#ok<AGROW>
    end
    if (isempty(B))
        X(idx) = {''};
    else
        X(idx) = joincols_(B);   % (one text each)
    end
end

%% -------------------------------------------------------------------------
function t = joincols_(X)
% each column of the cell X joined into one text (a row cell)
g = [X{:}];
t = mat2cell(reshape(g, 1, numel(g)), 1, sum(cellfun('length', X), 1));
