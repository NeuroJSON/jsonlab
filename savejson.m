function output = savejson(rootname, obj, varargin)
%
% json=savejson(obj)
%    or
% json=savejson(rootname,obj,filename)
% json=savejson(rootname,obj,opt)
% json=savejson(rootname,obj,'param1',value1,'param2',value2,...)
%
% convert a MATLAB object (cell, struct or array) into a JSON (JavaScript
% Object Notation) string
%
% author: Qianqian Fang (q.fang <at> neu.edu)
% initially created on 2011/09/09
%
% input:
%      rootname: the name of the root-object, when set to '', the root name
%           is ignored, however, when opt.ForceRootName is set to 1 (see below),
%           the MATLAB variable name will be used as the root name.
%      obj: a MATLAB object (array, cell, cell array, struct, struct array,
%           class instance).
%      filename: a string for the file name to save the output JSON data.
%      opt: a struct for additional options, ignore to use default values.
%           opt can have the following fields (first in [.|.] is the default)
%
%           FileName [''|string]: a file name to save the output JSON data
%           FloatFormat ['%.16g'|string]: format to show each numeric element
%                         of a 1D/2D array;
%           IntFormat ['%.0f'|string]: format to display integer elements
%                         of a 1D/2D array;
%           ArrayIndent [1|0]: if 1, output explicit data array with
%                         precedent indentation; if 0, no indentation
%           ArrayToStruct[0|1]: when set to 0, savejson outputs 1D/2D
%                         array in JSON array format; if sets to 1, an
%                         array will be shown as a struct with fields
%                         "_ArrayType_", "_ArraySize_" and "_ArrayData_"; for
%                         sparse arrays, the non-zero elements will be
%                         saved to _ArrayData_ field in triplet-format i.e.
%                         (ix,iy,val) and "_ArrayIsSparse_" will be added
%                         with a value of 1; for a complex array, the
%                         _ArrayData_ array will include two columns
%                         (4 for sparse) to record the real and imaginary
%                         parts, and also "_ArrayIsComplex_":1 is added.
%           NestArray    [0|1]: If set to 1, use nested array constructs
%                         to store N-dimensional arrays; if set to 0,
%                         use the annotated array format defined in the
%                         JData Specification (Draft 1 or later).
%           ParseLogical [0|1]: if this is set to 1, logical array elem
%                         will use true/false rather than 1/0.
%           SingletArray [0|1]: if this is set to 1, arrays with a single
%                         numerical element will be shown without a square
%                         bracket, unless it is the root object; if 0, square
%                         brackets are forced for any numerical arrays.
%           SingletCell  [1|0]: if 1, always enclose a cell with "[]"
%                         even it has only one element; if 0, brackets
%                         are ignored when a cell has only 1 element.
%           EmptyArrayAsNull  [0|1]: if set to 1, convert an empty array to
%                         JSON null object; empty cells remain mapped to []
%           ForceRootName [0|1]: when set to 1 and rootname is empty, savejson
%                         will use the name of the passed obj variable as the
%                         root object name; if obj is an expression and
%                         does not have a name, 'root' will be used; if this
%                         is set to 0 and rootname is empty, the root level
%                         will be merged down to the lower level.
%           Inf ['"$1_Inf_"'|string]: a customized regular expression pattern
%                         to represent +/-Inf. The matched pattern is '([-+]*)Inf'
%                         and $1 represents the sign. For those who want to use
%                         1e999 to represent Inf, they can set opt.Inf to '$11e999'
%           NaN ['"_NaN_"'|string]: a customized regular expression pattern
%                         to represent NaN
%           JSONP [''|string]: to generate a JSONP output (JSON with padding),
%                         for example, if opt.JSONP='foo', the JSON data is
%                         wrapped inside a function call as 'foo(...);'
%           UnpackHex [1|0]: convert the 0x[hex code] output by loadjson
%                         back to the string form
%           SaveBinary [1|0]: 1 - save the JSON file in binary mode; 0 - text mode.
%           Backend ['auto'|'mex'|'m']: 'auto' uses the compiled jdai MEX
%                         backend (from the jdai library) when it is on the
%                         path and handles the options, else this file's
%                         code; 'mex' requires jdai; 'm' never uses it
%           Compact [0|1]: 1- out compact JSON format (remove all newlines and tabs)
%           Compression  'zlib', 'gzip', 'lzma', 'lzip', 'lz4', 'lz4hc', 'zstd', 'labelac' or 'slabelac'
%                         (label arrays: segmentations, masks; experimental), 'base64'
%                         (Base64 text as the codec, stored as the string) or 'identity'
%                         (the bytes as they are, as Base64 text in JSON), or a cell of
%                         these names: several codecs, applied from the last to the first
%                         ({'base64','zlib'}: zlib, then base64): specify array
%                         compression method. The
%                         data compression only applicable to numerical arrays
%                         in 3D or higher dimensions, or when ArrayToStruct
%                         is 1 for 1D or 2D arrays. If one wants to
%                         compress a long string, one must convert
%                         it to uint8 or int8 array first. The compressed
%                         array uses three extra fields
%                         "_ArrayZipType_": the opt.Compression value.
%                         "_ArrayZipSize_": a 1D integer array to
%                            store the pre-compressed (but post-processed)
%                            array dimensions, and
%                         "_ArrayZipData_": the "base64" encoded
%                             compressed binary array data.
%           CompressArraySize [300|int]: only to compress an array if the total
%                         element count is larger than this number.
%           CompressStringSize [inf|int]: only to compress a string if the total
%                         element count is larger than this number.
%           FormatVersion [3|float]: set the JSONLab output version; since
%                         v2.0, JSONLab uses JData specification Draft 1
%                         for output format, it is incompatible with all
%                         previous releases; if old output is desired,
%                         please set FormatVersion to 1.9 or earlier.
%           Encoding ['']: json file encoding. Support all encodings of
%                         fopen() function
%           Append [0|1]: if set to 1, append a new object at the end of the file.
%           Endian ['n'|'b','l']: Endianness of the output file ('n': native,
%                         'b': big endian, 'l': little-endian)
%           PreEncode [1|0]: if set to 1, call jdataencode first to preprocess
%                         the input data before saving
%           BuiltinJSON [0|1]: if set to 1, this function attempts to call
%                         jsonencode, if presents (MATLAB R2016b or Octave
%                         6) first. If jsonencode does not exist or failed,
%                         this function falls back to the jsonlab savejson
%           Whitespaces_: a struct customizing delimiters, including
%                           tab: sprintf('\t')        indentation
%                           newline: sprintf('\n')    newline between items
%                           sep: ','                  delim. between items
%                           quote: '"'                quotes for obj name
%                           array: '[]'               start/end of array
%                           obj: '{}'                 start/end of object
%                         for example, when printing a compact JSON string,
%                         the savejson function internally use
%                           struct('tab', '', 'newline', '', 'sep', ',')
%
%        opt can be replaced by a list of ('param',value) pairs. The param
%        string is equivalent to a field in opt and is case sensitive.
% output:
%      json: a string in the JSON format (see http://json.org)
%
% examples:
%      jsonmesh=struct('MeshNode',[0 0 0;1 0 0;0 1 0;1 1 0;0 0 1;1 0 1;0 1 1;1 1 1],...
%               'MeshElem',[1 2 4 8;1 3 4 8;1 2 6 8;1 5 6 8;1 5 7 8;1 3 7 8],...
%               'MeshSurf',[1 2 4;1 2 6;1 3 4;1 3 7;1 5 6;1 5 7;...
%                          2 8 4;2 8 6;3 8 4;3 8 7;5 8 6;5 8 7],...
%               'MeshCreator','FangQ','MeshTitle','T6 Cube',...
%               'SpecialData',[nan, inf, -inf]);
%      savejson('jmesh',jsonmesh)
%      savejson('',jsonmesh,'ArrayIndent',0,'FloatFormat','\t%.5g')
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

% the compiled backend (the jdai MEX file, from the jdai library) when it is on the path: the same text,
% much faster; options and values it does not handle, and any error, fall back to the code below
backend = lower(jsonopt('Backend', 'auto', opt));
if (~strcmp(backend, 'm') && exist('jdai_mex', 'file') == 3 && ischar(jsonopt('FileName', '', opt)))
    try
        mexroot = rootname;
        if (isempty(mexroot) && jsonopt('ForceRootName', 0, opt) && ~isstruct(obj) && ~iscell(obj))
            mexroot = varname;
        end
        if (nargout > 0 || isempty(jsonopt('FileName', '', opt)))
            output = jdai.savejson(mexroot, obj, opt);
        else
            jdai.savejson(mexroot, obj, opt);
        end
        return
    catch err
        if (strcmp(backend, 'mex'))
            rethrow(err);
        end
    end
end

opt.isoctave = isoctavemesh;

opt.compression = jsonopt('Compression', 'zlib', opt);
opt.nestarray = jsonopt('NestArray', 0, opt);
opt.compact = jsonopt('Compact', 0, opt);
opt.singletcell = jsonopt('SingletCell', 1, opt);
opt.singletarray = jsonopt('SingletArray', 0, opt);
opt.formatversion = jsonopt('FormatVersion', 3, opt);
opt.compressarraysize = jsonopt('CompressArraySize', 300, opt);
opt.zipscalar_ = ~isempty(opt.compression) && opt.compressarraysize < 1;   % scalars are compressed too
opt.compressstringsize = jsonopt('CompressStringSize', inf, opt);
opt.intformat = jsonopt('IntFormat', '%.0f', opt);
opt.floatformat = jsonopt('FloatFormat', '%.16g', opt);
opt.unpackhex = jsonopt('UnpackHex', 1, opt);
opt.arraytostruct = jsonopt('ArrayToStruct', 0, opt);
opt.parselogical = jsonopt('ParseLogical', 0, opt);
opt.arrayindent = jsonopt('ArrayIndent', 1, opt);
opt.emptyarrayasnull = jsonopt('EmptyArrayAsNull', 0, opt);
opt.inf = jsonopt('Inf', '"$1_Inf_"', opt);
opt.nan = jsonopt('NaN', '"_NaN_"', opt);
opt.num2cell_ = 0;
opt.nosubstruct_ = 0;

% Pre-compute commonly used format strings for sprintf
opt.floatformat_sep = [opt.floatformat ','];
opt.intformat_sep = [opt.intformat ','];

if (jsonopt('BuiltinJSON', 0, opt) && exist('jsonencode', 'builtin'))
    try
        obj = jdataencode(obj, 'Base64', 1, 'AnnotateArray', 1, 'UseArrayZipSize', 1, opt);
        if (isempty(rootname))
            json = jsonencode(obj);
        else
            json = jsonencode(struct(rootname, obj));
        end
        % (MATLAB field names x0x5F_..._ hold JData's _..._ keys: jsonencode writes them as they are)
        json = regexprep(json, '(?<!\\)"x0x5F_(\w*)":', '"_$1":');
        if (isempty(regexp(json, '^[{\[]', 'once')))
            json = ['[', json, ']'];
        end
        if (nargout > 0)
            output = json;
        end
        return
    catch
        warning('built-in jsonencode function failed to encode the data, fallback to savejson');
    end
end

if (jsonopt('PreEncode', 1, opt) && needsjd_(obj, opt))
    obj = jdataencode(obj, 'Base64', 1, 'UseArrayZipSize', 0, opt);
end

dozip = opt.compression;
if (~isempty(dozip))
    % (a name, or a list of them: several codecs, the last in the list applied first)
    names = dozip;
    if (ischar(names) || isa(names, 'string'))
        names = cellstr(names);
    end
    names = cellfun(@(m) lower(char(m)), reshape(names, 1, []), 'UniformOutput', false);
    for k = 1:numel(names)
        if (~ismember(names{k}, {'zlib', 'gzip', 'lzma', 'lzip', 'lz4', 'lz4hc', 'zstd', 'labelac', 'slabelac', 'base64', 'identity'}) && ...
            ~strncmp(names{k}, 'blosc2', 6))
            error('compression method "%s" is not supported', names{k});
        end
    end
    % normalized once: a lower-case name (one codec), or a row of them
    if (numel(names) == 1)
        names = names{1};
    end
    opt.compression = names;
    dozip = names;
end

rootisarray = 0;
rootlevel = 1;
forceroot = jsonopt('ForceRootName', 0, opt);
if ((isnumeric(obj) || islogical(obj) || ischar(obj) || isstruct(obj) || ...
     iscell(obj) || isobject(obj)) && isempty(rootname) && forceroot == 0)
    rootisarray = 1;
    rootlevel = 0;
else
    if (isempty(rootname))
        rootname = varname;
    end
end
if ((isa(obj, 'containers.Map') && ~strcmp(obj.KeyType, 'char')) || (isa(obj, 'dictionary') && ~strcmp(obj.types, 'string')))
    rootisarray = 0;
end
if ((isstruct(obj) || iscell(obj)) && isempty(rootname) && forceroot)
    rootname = 'root';
end

whitespaces = struct('tab', sprintf('\t'), 'newline', sprintf('\n'), 'sep', sprintf(',\n'), 'quote', '"', 'array', '[]', 'obj', '{}');
if (opt.compact == 1)
    whitespaces = struct('tab', '', 'newline', '', 'sep', ',', 'quote', '"', 'array', '[]', 'obj', '{}');
end
if (~isfield(opt, 'whitespaces_'))
    opt.whitespaces_ = whitespaces;
else
    opt.whitespaces_ = mergestruct(whitespaces, opt.whitespaces_);
end

% Pre-compute whitespace strings for performance
opt.ws_ = opt.whitespaces_;
opt.arraytypefield_ = encodevarname('_ArrayType_', opt.unpackhex);
opt.bytestreamfield_ = encodevarname('_ByteStream_', opt.unpackhex);
% the indentation of each level (0 to 1023), built once rather than at every value
opt.pads_ = cell(1, 1024);
opt.pads_{1} = '';
for k = 2:1024
    opt.pads_{k} = [opt.pads_{k - 1}, opt.ws_.tab];
end

nl = whitespaces.newline;

json = obj2json(rootname, obj, rootlevel, opt);

if (rootisarray)
    json = [json, nl];
else
    json = ['{', nl, json, nl, '}', sprintf('\n')];
end

jsonp = jsonopt('JSONP', '', opt);
if (~isempty(jsonp))
    json = [jsonp, '(', json, ');', nl];
end

% save to a file if FileName is set, suggested by Patrick Rapin
filename = jsonopt('FileName', '', opt);
if (~isempty(filename))
    if (jsonopt('UTF8', 1, opt) && exist('unicode2native', 'builtin'))
        json = unicode2native(json);
    end

    encoding = jsonopt('Encoding', '', opt);
    endian = jsonopt('Endian', 'n', opt);
    mode = 'w';
    if (jsonopt('Append', 0, opt))
        mode = 'a';
    end
    if (jsonopt('SaveBinary', 1, opt) == 1)
        if (isempty(encoding))
            fid = fopen(filename, [mode 'b'], endian);
        else
            fid = fopen(filename, [mode 'b'], endian, encoding);
        end
        fwrite(fid, json);
    else
        if (isempty(encoding))
            fid = fopen(filename, [mode 't'], endian);
        else
            fid = fopen(filename, [mode 't'], endian, encoding);
        end
        fwrite(fid, json, 'char');
    end
    fclose(fid);
end

if (nargout > 0 || isempty(filename))
    output = json;
end

%% -------------------------------------------------------------------------
function name = dvn_(name, opt)
% decodevarname, for the names that may hold an encoded character (0x..)
if (~isempty(strfind(name, '0x')))
    name = decodevarname(name, opt.unpackhex);
end

%% -------------------------------------------------------------------------
function tf = needsjd_(x, opt)
% whether jdataencode would change x: only for what is not a plain value (an N-D, complex,
% sparse or large numeric array, a map, a table, an object, ...); checked a level of the tree
% at a time, all values of the level together
tf = true;
if (jsonopt('AnnotateArray', 0, opt) || jsonopt('UseArrayShape', 0, opt) || jsonopt('NestArray', 0, opt))
    return
end
L = {x};
zip = ~isempty(opt.compression);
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
    if (any(isnum))
        v = L(isnum);
        if (any(cellfun('ndims', v) > 2) || ~all(cellfun('isreal', v)))
            return
        end
        if (zip && any(cellfun('prodofsize', v) > opt.compressarraysize))
            return
        end
        if (any(cellfun(@issparse, v(cellfun('isclass', v, 'double') | cellfun('islogical', v)))))
            return
        end
    end
    if (~any(isce | isst))
        break
    end
    kids = [cellfun(@(c) reshape(c, [], 1), L(isce), 'UniformOutput', false); ...
            cellfun(@(s) reshape(struct2cell(s(:)), [], 1), L(isst), 'UniformOutput', false)];
    L = vertcat(kids{:});
end
tf = false;

%% -------------------------------------------------------------------------
function txt = obj2json(name, item, level, varargin)
% Inline type checking for most common types to reduce function call overhead
opt = varargin{1};
if (iscell(item))
    txt = cell2json(name, item, level, opt);
elseif (isstruct(item))
    txt = struct2json(name, item, level, opt);
elseif (ischar(item))
    bytes = [];
    if (ndims(item) > 2)  % an N-D char array: annotated, as its UTF-8 bytes
        bytes = utf8char_(item, opt.isoctave);
        if (~ischar(bytes))
            error('the rows of an N-D char array must have the same UTF-8 length; use a cell array of strings');
        end
        txt = mat2json(name, bytes, level, opt);
        return
    end
    if (~isempty(opt.compression) && numel(item) >= opt.compressstringsize)
        bytes = utf8char_(item, opt.isoctave);  % the UTF-8 bytes ([] if rows differ in length)
    end
    if (ischar(bytes))
        opt.compressarraysize = 0;  % compressed whatever its length: plain, a char array is numbers
        txt = mat2json(name, bytes, level, opt);
    else
        txt = str2json(name, item, level, opt);
    end
elseif (isnumeric(item) || islogical(item))
    txt = mat2json(name, item, level, opt);
elseif (isa(item, 'string') && numel(item) > 1)
    txt = cell2json(name, item, level, opt);
elseif (isa(item, 'jdict'))
    txt = obj2json(name, item.v(), level, opt);
elseif (isa(item, 'timeseries'))
    txt = mat2json(name, item, level, opt);
elseif (isa(item, 'function_handle'))
    txt = struct2json(name, functions(item), level, opt);
elseif (isa(item, 'containers.Map') || isa(item, 'dictionary'))
    txt = map2json(name, item, level, opt);
elseif (isa(item, 'categorical'))
    txt = cell2json(name, cellstr(item), level, opt);
elseif (isa(item, 'table'))
    txt = matlabtable2json(name, item, level, opt);
elseif (isa(item, 'graph') || isa(item, 'digraph'))
    txt = struct2json(name, jdataencode(item), level, opt);
elseif (isobject(item))
    txt = matlabobject2json(name, item, level, opt);
else
    txt = any2json(name, item, level, opt);
end

%% -------------------------------------------------------------------------
function txt = cell2json(name, item, level, opt)
if (~iscell(item) && ~isa(item, 'string'))
    error('input is not a cell or string array');
end
isnum2cell = opt.num2cell_;

if (isnum2cell)
    item = squeeze(item);
    if (~isvector(item))
        item = permute(item, ndims(item):-1:1);
    end
end

dim = size(item);
len = numel(item);
ws = opt.ws_;
nl = ws.newline;
bracketlevel = ~opt.singletcell;

if (len > bracketlevel)
    padding0 = opt.pads_{level + 1};
    if (~isempty(name))
        txt = {[padding0, ws.quote, dvn_(name, opt), ws.quote, ':', ws.array(1), nl]};
        name = '';
    else
        txt = {[padding0, ws.array(1), nl]};
    end
elseif (len == 0)
    padding0 = opt.pads_{level + 1};
    if (~isempty(name))
        txt = [padding0, ws.quote, dvn_(name, opt), ws.quote, ':', ws.array];
    else
        txt = [padding0, ws.array];
    end
    return
else
    txt = cell(1, len * 2);
end

if (size(item, 1) > 1)
    item = num2cell(item, 2:ndims(item))';
end

itemlen = length(item);
nextlevel = level + (dim(1) > 1) + (len > bracketlevel);

% Pre-allocate output cell array
if (len > bracketlevel)
    outcell = cell(1, itemlen * 2 + 2);
    outcell{1} = txt{1};
    idx = 2;
else
    outcell = cell(1, itemlen * 2);
    idx = 1;
end

sep1 = [',', nl];
fast = (isempty(name) && nextlevel > 0 && opt.singletarray == 0 && ~opt.arraytostruct && ~opt.zipscalar_);   % (a root scalar keeps its [ ])
inner = opt.pads_{nextlevel + 1};
quote = ws.quote;
done = false(1, itemlen);
if (fast && itemlen > 1)
    isS = find(cellfun('isclass', item, 'struct') & cellfun('prodofsize', item) == 1);
    if (numel(isS) > 1)
        stxt = cell(1, itemlen);
        stxt(isS) = structlist2json_(item(isS), '', nextlevel, opt);
        done(isS) = true;
    end
end
for i = 1:itemlen
    v = item{i};
    if (done(i))
        outcell{idx} = stxt{i};
    elseif (fast && numel(v) == 1 && isa(v, 'double') && isreal(v) && ~issparse(v) && isfinite(v))
        outcell{idx} = [inner, sprintf(opt.floatformat, v)];
    elseif (fast && ischar(v) && size(v, 1) == 1 && ndims(v) == 2 && numel(v) < opt.compressstringsize)
        b = double(v);
        if (any(b < 32 | b > 126 | b == 34 | b == 92))
            v = escapejsonstring(v, opt);
        end
        outcell{idx} = [inner, quote, v, quote];
    else
        outcell{idx} = obj2json(name, v, nextlevel, opt);
    end
    idx = idx + 1;
    if (i < itemlen)
        outcell{idx} = sep1;
        idx = idx + 1;
    end
end

if (len > bracketlevel)
    padding0 = opt.pads_{level + 1};
    outcell{idx} = [nl, padding0, ws.array(2)];
    idx = idx + 1;
end
txt = [outcell{1:idx - 1}];

%% -------------------------------------------------------------------------
function txt = struct2json(name, item, level, opt)
if (~isstruct(item))
    error('input is not a struct');
end
dim = size(item);
if (ndims(item) > 2) % for 3D or higher dimensions, flatten to 2D for now
    item = reshape(item, dim(1), numel(item) / dim(1));
    dim = size(item);
end
len = numel(item);
forcearray = (len > 1 || (opt.singletarray == 1 && level > 0));
ws = opt.ws_;
nl = ws.newline;
tab = ws.tab;

% Pre-compute padding strings once
padding0 = opt.pads_{level + 1};
padding2 = opt.pads_{level + 1 + 1};
padding1 = opt.pads_{level + (dim(1) > 1) + forcearray + 1};

% Check for ArrayType annotation once
if (isfield(item, opt.arraytypefield_))
    opt.nosubstruct_ = 1;
end

if (isempty(item))
    if (~isempty(name))
        txt = [padding0, ws.quote, dvn_(name, opt), ws.quote, ':', ws.array];
    else
        txt = [padding0, ws.array];
    end
    return
end

% Get field names once for all elements (assumes uniform struct array)
names = fieldnames(item);
numfields = length(names);

% Pre-encode field names and check ByteStream once
byteStreamField = opt.bytestreamfield_;
% the members written here rather than through obj2json: real double and logical scalars and
% one-line strings, as mat2json/str2json write them
dnames = names;
k = find(~cellfun('isempty', strfind(names, '0x')));
for e = k(:)'
    dnames{e} = decodevarname(names{e}, opt.unpackhex);
end
quote = ws.quote;
fast = (opt.singletarray == 0 && ~opt.nosubstruct_ && ~opt.arraytostruct && ~opt.zipscalar_);
ffmt = opt.floatformat;
inner = opt.pads_{level + (dim(1) > 1) + 1 + forcearray + 1};
plainstr = ~strcmp(dnames, '_ArrayZipData_') & ~strcmp(names, byteStreamField);
decodedName = dvn_(name, opt);

% Estimate output size and pre-allocate
estsize = len * (numfields * 4 + 10) + 20;
outcell = cell(1, estsize);
idx = 1;

if (~isempty(name))
    if (forcearray)
        outcell{idx} = [padding0, ws.quote, decodedName, ws.quote, ':', ws.array(1), nl];
        idx = idx + 1;
    end
else
    if (forcearray)
        outcell{idx} = [padding0, ws.array(1), nl];
        idx = idx + 1;
    end
end

levelInner = level + (dim(1) > 1) + 1 + forcearray;
commaNl = [',', nl];

% a struct array: all its members written at once
if (fast && len > 1)
    body = structarray2json_(item, names, dnames, plainstr, dim, padding1, padding2, inner, levelInner, opt);
    if (forcearray)
        txt = [outcell{1:idx - 1}, body, nl, padding0, ws.array(2)];
    else
        txt = [outcell{1:idx - 1}, body];
    end
    return
end

for j = 1:dim(2)
    if (dim(1) > 1)
        outcell{idx} = [padding2, ws.array(1), nl];
        idx = idx + 1;
    end
    for i = 1:dim(1)
        if (~isempty(name) && len == 1 && ~forcearray)
            outcell{idx} = [padding1, ws.quote, decodedName, ws.quote, ':', ws.obj(1), nl];
        else
            outcell{idx} = [padding1, ws.obj(1), nl];
        end
        idx = idx + 1;

        if (numfields > 0)
            itemij = item(i, j);
            for e = 1:numfields
                fname = names{e};
                fval = itemij.(fname);
                if (fast && numel(fval) == 1 && (isa(fval, 'double') || islogical(fval)) && isreal(fval) && ...
                    ~issparse(fval) && isfinite(fval))
                    if (islogical(fval))
                        if (fval)
                            outcell{idx} = [inner, quote, dnames{e}, quote, ':true'];
                        else
                            outcell{idx} = [inner, quote, dnames{e}, quote, ':false'];
                        end
                    else
                        outcell{idx} = [inner, quote, dnames{e}, quote, ':', sprintf(ffmt, fval)];
                    end
                elseif (fast && ischar(fval) && size(fval, 1) == 1 && ndims(fval) == 2 && plainstr(e) && ...
                        numel(fval) < opt.compressstringsize)
                    b = double(fval);
                    if (any(b < 32 | b > 126 | b == 34 | b == 92))
                        fval = escapejsonstring(fval, opt);
                    end
                    outcell{idx} = [inner, quote, dnames{e}, quote, ':', quote, fval, quote];
                elseif (opt.nosubstruct_ && ischar(fval)) || strcmp(fname, byteStreamField) || ...
                        (~ischar(fval) && strcmp(fname, 'x0x5F_ByteStream_'))  % Octave keeps a leading _
                    if (~ischar(fval))  % _ByteStream_ bytes (e.g. a NIfTI extension): Base64 text in JSON
                        fval = char(base64encode(uint8(fval(:)')));
                    end
                    outcell{idx} = str2json(fname, fval, levelInner, opt);
                else
                    outcell{idx} = obj2json(fname, fval, levelInner, opt);
                end
                idx = idx + 1;
                if (e < numfields)
                    outcell{idx} = ',';
                    idx = idx + 1;
                end
                outcell{idx} = nl;
                idx = idx + 1;
            end
        end
        outcell{idx} = [padding1, ws.obj(2)];
        idx = idx + 1;
        if (i < dim(1))
            outcell{idx} = commaNl;
            idx = idx + 1;
        end
    end
    if (dim(1) > 1)
        outcell{idx} = [nl, padding2, ws.array(2)];
        idx = idx + 1;
    end
    if (j < dim(2))
        outcell{idx} = commaNl;
        idx = idx + 1;
    end
end
if (forcearray)
    outcell{idx} = [nl, padding0, ws.array(2)];
    idx = idx + 1;
end
txt = [outcell{1:idx - 1}];

%% -------------------------------------------------------------------------
function txt = structarray2json_(item, names, dnames, plainstr, dim, padding1, padding2, inner, levelInner, opt, open)
% (with open: the opening of each element, and txt a cell of the elements' texts)
% the elements of a struct array, as struct2json writes them one by one: the members that are
% numbers, logicals and one-line strings of all elements formatted together, the rest by obj2json
ws = opt.ws_;
nl = ws.newline;
q = ws.quote;
N = numel(item);
F = numel(names);
commaNl = [',', nl];
if (F > 0)
    C = reshape(struct2cell(item(:)), F, N);
    V = C;
    P = cell(F, N);
    P(:) = {''};
    Q = P;
    sz = cellfun('prodofsize', C);
    isd = cellfun('isclass', C, 'double');
    isl = cellfun('islogical', C);
    num = (isd | isl) & sz == 1 & cellfun('isreal', C);
    if (any(num(:)))
        vals = C(num);
        x = [vals{:}];
        keep = true(size(vals));
        if (issparse(x))
            keep = ~cellfun(@issparse, vals(:))';
            x = full(x);
        end
        keep = keep(:)' & isfinite(double(x(:)'));
        k = find(num);
        num(k(~keep)) = false;
        k = k(keep);
        x = x(keep);
        lg = isl(k);
        txt = cell(1, numel(k));
        tf = {'false', 'true'};
        txt(lg) = tf(double(x(lg)) + 1);
        if (any(~lg))
            s = sprintf([opt.floatformat char(1)], double(x(~lg)));
            pos = find(s == char(1));
            s(pos) = [];
            txt(~lg) = mat2cell(s, 1, diff([0, pos]) - 1);
        end
        V(k) = txt;
        pn = cell(F, 1);
        for e = 1:F
            pn{e} = [inner, q, dnames{e}, q, ':'];
        end
        [r, ~] = ind2sub([F, N], k);
        P(k) = pn(r);
    end
    str = cellfun('isclass', C, 'char') & cellfun('size', C, 1) == 1 & cellfun('ndims', C) == 2 & ...
          plainstr(:, ones(1, N)) & sz < opt.compressstringsize;
    if (any(str(:)))
        k = find(str);
        vals = C(k);
        all1 = [vals{:}];
        b = double(all1);
        cb = cumsum(b < 32 | b > 126 | b == 34 | b == 92);
        en = cumsum(sz(k));
        en = en(:)';
        st = [0, en(1:end - 1)];
        cbz = [0, cb];
        bad = find(cbz(en + 1) - cbz(st + 1) > 0);
        for i = bad
            vals{i} = escapejsonstring(vals{i}, opt);
        end
        V(k) = vals;
        ps = cell(F, 1);
        for e = 1:F
            ps{e} = [inner, q, dnames{e}, q, ':', q];
        end
        [r, ~] = ind2sub([F, N], k);
        P(k) = ps(r);
        Q(k) = {q};
    end
    % the rest: the scalar structs of a member together, the others one by one
    other = ~num & ~str;
    if (any(other(:)))
        bsf = opt.bytestreamfield_;
        sst = other & cellfun('isclass', C, 'struct') & sz == 1;
        for e = 1:F
            k = find(sst(e, :));
            if (numel(k) > 1 && ~strcmp(names{e}, bsf))
                V(e, k) = structlist2json_(C(e, k), names{e}, levelInner, opt);
                other(e, k) = false;
            end
        end
        for i = find(other(:))'
            [e, ~] = ind2sub([F, N], i);
            if (strcmp(names{e}, bsf))
                if (~ischar(C{i}))  % _ByteStream_ bytes: Base64 text in JSON (as in a scalar struct)
                    C{i} = char(base64encode(uint8(C{i}(:)')));
                end
                V{i} = str2json(names{e}, C{i}, levelInner, opt);
            else
                V{i} = obj2json(names{e}, C{i}, levelInner, opt);
            end
        end
    end
    B = cell(4 * F + 4, N);
    B(3:4:4 * F, :) = P;
    B(4:4:4 * F + 1, :) = V;
    B(5:4:4 * F + 2, :) = Q;
    B(6:4:4 * F + 3, :) = {commaNl};
    B(4 * F + 2, :) = {nl};
else
    B = cell(4, N);
end
B(2, :) = {[padding1, ws.obj(1), nl]};
B(end - 1, :) = {[padding1, ws.obj(2)]};
B(1, :) = {''};
if (nargin > 10)
    B(2, :) = {open};
    B(end, :) = {''};
    cl = sum(cellfun('length', B), 1);
    txt = mat2cell([B{:}], 1, cl);
    return
end
% the separators between elements, and the brackets of each column of a 2-D struct array
[i, j] = ind2sub(dim, 1:N);
B(1, :) = {''};
B(end, :) = {commaNl};
last = (i == dim(1));
if (dim(1) > 1)
    B(1, i == 1) = {[padding2, ws.array(1), nl]};
    B(end, last & j < dim(2)) = {[nl, padding2, ws.array(2), commaNl]};
    B(end, last & j == dim(2)) = {[nl, padding2, ws.array(2)]};
else
    B(end, last & j == dim(2)) = {''};
end
txt = [B{:}];

%% -------------------------------------------------------------------------
function txt = structlist2json_(cells, name, level, opt)
% the texts of the scalar structs cells{k}, each as struct2json(name, cells{k}, level, opt)
% writes it: those with the same member names written together as one struct array
n = numel(cells);
txt = cell(1, n);
if (opt.singletarray || opt.nosubstruct_ || opt.arraytostruct || opt.zipscalar_)
    for k = 1:n
        txt{k} = struct2json(name, cells{k}, level, opt);
    end
    return
end
sig = cell(1, n);
for k = 1:n
    f = fieldnames(cells{k});
    sig{k} = sprintf('%s,', f{:});
end
[us, ~, g] = unique(sig);
ws = opt.ws_;
q = ws.quote;
padding1 = opt.pads_{level + 1};
if (isempty(name))
    open = [padding1, ws.obj(1), ws.newline];
else
    open = [padding1, q, dvn_(name, opt), q, ':', ws.obj(1), ws.newline];
end
for u = 1:numel(us)
    k = find(g == u);
    names = fieldnames(cells{k(1)});
    if (numel(k) == 1 || any(strcmp(names, opt.arraytypefield_)))
        for i = k(:)'
            txt{i} = struct2json(name, cells{i}, level, opt);
        end
        continue
    end
    S = [cells{k}];
    dnames = names;
    j = find(~cellfun('isempty', strfind(names, '0x')));
    for e = j(:)'
        dnames{e} = decodevarname(names{e}, opt.unpackhex);
    end
    plainstr = ~strcmp(dnames, '_ArrayZipData_') & ~strcmp(names, opt.bytestreamfield_);
    txt(k) = structarray2json_(S, names, dnames, plainstr, [1, numel(k)], padding1, '', ...
                               opt.pads_{level + 2}, level + 1, opt, open);
end

%% -------------------------------------------------------------------------
function txt = map2json(name, item, level, opt)
itemtype = isa(item, 'containers.Map');
dim = size(item);

if (isa(item, 'dictionary'))
    itemtype = 2;
    dim = item.numEntries;
end
if (itemtype == 0)
    error('input is not a containers.Map or dictionary class');
end
names = keys(item);
val = values(item);

if (~iscell(names))
    names = num2cell(names, ndims(names));
end

if (~iscell(val))
    val = num2cell(val, ndims(val));
end

if ((itemtype == 1 && ~strcmp(item.KeyType, 'char')) || (itemtype == 2 && ~strcmp(item.types, 'string')))
    mm = cell(1, length(names));
    for i = 1:length(names)
        mm{i} = {names{i}, val{i}};
    end
    if (isempty(name))
        txt = obj2json('_MapData_', mm, level + 1, opt);
    else
        temp = struct(name, struct());
        if (opt.isoctave)
            temp.(name).('_MapData_') = mm;
        else
            temp.(name).('x0x5F_MapData_') = mm;
        end
        txt = obj2json(name, temp.(name), level, opt);
    end
    return
end

ws = opt.ws_;
padding0 = opt.pads_{level + 1};
nl = ws.newline;

if (isempty(item))
    if (~isempty(name))
        txt = [padding0, ws.quote, dvn_(name, opt), ws.quote, ':', ws.array];
    else
        txt = [padding0, ws.array];
    end
    return
end

% Pre-allocate
maxlen = dim(1) * 3 + 10;
outcell = cell(1, maxlen);
idx = 1;

if (~isempty(name))
    outcell{idx} = [padding0, ws.quote, dvn_(name, opt), ws.quote, ':', ws.obj(1), nl];
else
    outcell{idx} = [padding0, ws.obj(1), nl];
end
idx = idx + 1;

for i = 1:dim(1)
    if (isempty(names{i}))
        outcell{idx} = obj2json('x0x0_', val{i}, level + 1, opt);
    else
        outcell{idx} = obj2json(char(names{i}), val{i}, level + 1, opt);
    end
    idx = idx + 1;
    if (i < length(names))
        outcell{idx} = ',';
        idx = idx + 1;
    end
    if (i < dim(1))
        outcell{idx} = nl;
        idx = idx + 1;
    end
end
outcell{idx} = nl;
idx = idx + 1;
outcell{idx} = padding0;
idx = idx + 1;
outcell{idx} = ws.obj(2);
idx = idx + 1;
txt = [outcell{1:idx - 1}];

%% -------------------------------------------------------------------------
function txt = str2json(name, item, level, opt)
if (~ischar(item))
    error('input is not a string');
end
item = reshape(item, max(size(item), [1 0]));
len = size(item, 1);
ws = opt.ws_;
padding1 = opt.pads_{level + 1};
nl = ws.newline;
quote = ws.quote;

decodedname = dvn_(name, opt);
isArrayZipData = strcmp('_ArrayZipData_', decodedname);

% Fast path for single-row strings (most common case)
if (len == 1)
    if (~isArrayZipData)
        val = escapejsonstring(item, opt);
    else
        val = item;
    end
    if (isempty(name))
        txt = [padding1, quote, val, quote];
    else
        txt = [padding1, quote, decodedname, quote, ':', quote, val, quote];
    end
    return
end

% Multi-row string handling
padding0 = opt.pads_{level + 1 + 1};
sep = ws.sep;

% Pre-allocate for multi-row
outcell = cell(1, len * 2 + 4);
idx = 1;

if (~isempty(name))
    outcell{idx} = [padding1, quote, decodedname, quote, ':', ws.array(1), nl];
else
    outcell{idx} = [padding1, ws.array(1), nl];
end
idx = idx + 1;

for e = 1:len
    if (~isArrayZipData)
        val = escapejsonstring(item(e, :), opt);
    else
        val = item(e, :);
    end
    outcell{idx} = [padding0, quote, val, quote];
    idx = idx + 1;
    if (e < len)
        outcell{idx} = sep;
        idx = idx + 1;
    end
end
outcell{idx} = nl;
idx = idx + 1;
outcell{idx} = padding1;
idx = idx + 1;
outcell{idx} = ws.array(2);
idx = idx + 1;
txt = [outcell{1:idx - 1}];

%% -------------------------------------------------------------------------
function txt = mat2json(name, item, level, opt)
if (~isnumeric(item) && ~islogical(item) && ~ischar(item) && ~isa(item, 'timeseries'))  % (handled below)
    error('input is not an array');
end
ws = opt.ws_;
padding1 = opt.pads_{level + 1};
padding0 = opt.pads_{level + 1 + 1};
nl = ws.newline;
sep = ws.sep;

dozip = opt.compression;
zipsize = opt.compressarraysize;
format = opt.formatversion;
isnest = opt.nestarray;

if (isa(item, 'timeseries'))
    if (item.TimeInfo.isUniform && item.TimeInfo.Increment == 1)
        if (ndims(item.Data) == 3 && size(item.Data, 1) == 1 && size(item.Data, 2) == 1)
            item = permute(item.Data, [2 3 1]);
        else
            item = squeeze(item.Data);
        end
    else
        item = [item.Time squeeze(item.Data)];
    end
end

if (~opt.nosubstruct_ && (((isnest == 0) && length(size(item)) > 2) || issparse(item) || ~isreal(item) || ...
                          (isempty(item) && any(size(item))) || opt.arraytostruct || (~isempty(dozip) && numel(item) > zipsize)))
    % Build header using cell array concatenation instead of sprintf
    sizestr = regexprep(mat2str(size(item)), '\s+', ',');
    classname = class(item);

    if (isempty(name))
        txt = [padding1, '{', nl, padding0, '"_ArrayType_":"', classname, '",', nl, padding0, '"_ArraySize_":', sizestr, ',', nl];
    else
        txt = [padding1, '"', dvn_(name, opt), '":{', nl, padding0, '"_ArrayType_":"', classname, '",', nl, padding0, '"_ArraySize_":', sizestr, ',', nl];
    end
else
    numtxt = matdata2json(item, level + 1, opt);
    if (isempty(name))
        txt = [padding1, numtxt];
    else
        txt = [padding1, ws.quote, dvn_(name, opt), ws.quote, ':', numtxt];
    end
    return
end

dataformat = '%s%s%s%s%s';

if (issparse(item))
    [ix, iy] = find(item);
    data = full(item(find(item)));
    if (~isreal(item))
        data = [real(data(:)), imag(data(:))];
        if (size(item, 1) == 1)
            % Kludge to have data's 'transposedness' match item's.
            % (Necessary for complex row vector handling below.)
            data = data';
        end
        txt = [txt, padding0, '"_ArrayIsComplex_":true', sep];
    end
    txt = [txt, padding0, '"_ArrayIsSparse_":true', sep];
    if (~isempty(dozip) && numel(data * 2) > zipsize)
        if (size(item, 1) == 1)
            % Row vector, store only column indices.
            fulldata = [iy(:), data'];
        elseif (size(item, 2) == 1)
            % Column vector, store only row indices.
            fulldata = [ix, data];
        else
            % General case, store row and column indices.
            fulldata = [ix, iy, data];
        end
        sizestr = regexprep(mat2str(size(fulldata)), '\s+', ',');
        txt = [txt, padding0, '"_ArrayZipSize_":', sizestr, sep];
        txt = [txt, padding0, '"_ArrayZipType_":', ziptypejson_(dozip), sep];
        [compfun, encodeparam] = zipcodec_(dozip, fulldata, opt);
        txt = [txt, padding0, '"_ArrayZipData_":"', zipjsontext_(compfun(typecast(fulldata(:), 'uint8'), encodeparam{:}), dozip), '"', nl];
    else
        if (size(item, 1) == 1)
            % Row vector, store only column indices.
            fulldata = [iy(:), data'];
        elseif (size(item, 2) == 1)
            % Column vector, store only row indices.
            fulldata = [ix, data];
        else
            % General case, store row and column indices.
            fulldata = [ix, iy, data];
        end
        txt = [txt, padding0, '"_ArrayData_":', matdata2json(fulldata', level + 2, opt), nl];
    end
else
    if (format > 1.9)
        item = permute(item, ndims(item):-1:1);
    end
    if (~isempty(dozip) && numel(item) > zipsize)
        if (isreal(item))
            fulldata = item(:)';
            if (islogical(fulldata) || ischar(fulldata))
                fulldata = uint8(fulldata);
            end
        else
            txt = [txt, padding0, '"_ArrayIsComplex_":true', sep];
            fulldata = [real(item(:)) imag(item(:))]';
        end
        sizestr = regexprep(mat2str(size(fulldata)), '\s+', ',');
        txt = [txt, padding0, '"_ArrayZipSize_":', sizestr, sep];
        txt = [txt, padding0, '"_ArrayZipType_":', ziptypejson_(dozip), sep];
        [compfun, encodeparam] = zipcodec_(dozip, fulldata, opt);
        if (islabelzip_(dozip))
            % labels: the element size and the two fastest dimensions (item is row-major now)
            encodeparam = {length(typecast(fulldata(1), 'uint8')), size(item, 1) * isreal(item) + numel(item) * ~isreal(item), size(item, 2) * isreal(item) + ~isreal(item)};
        end
        txt = [txt, padding0, '"_ArrayZipData_":"', zipjsontext_(compfun(typecast(fulldata(:), 'uint8'), encodeparam{:}), dozip), '"', nl];
    else
        if (isreal(item))
            txt = [txt, padding0, '"_ArrayData_":', matdata2json(item(:)', level + 2, opt), nl];
        else
            txt = [txt, padding0, '"_ArrayIsComplex_":true', sep];
            txt = [txt, padding0, '"_ArrayData_":', matdata2json([real(item(:)) imag(item(:))]', level + 2, opt), nl];
        end
    end
end

txt = [txt, padding1, ws.obj(2)];

%% -------------------------------------------------------------------------
function txt = matlabobject2json(name, item, level, opt)
try
    if numel(item) == 0 % empty object
        st = struct();
    elseif numel(item) == 1 %
        txt = str2json(name, char(item), level, opt);
        return
    else
        propertynames = properties(item);
        for p = 1:numel(propertynames)
            for o = numel(item):-1:1 % array of objects
                st(o).(propertynames{p}) = item(o).(propertynames{p});
            end
        end
    end
    txt = struct2json(name, st, level, opt);
catch
    txt = any2json(name, item, level, opt);
end

%% -------------------------------------------------------------------------
function txt = matlabtable2json(name, item, level, opt)
st = containers.Map();
st('_TableRecords_') = table2cell(item);
st('_TableRows_') = item.Properties.RowNames';
st('_TableCols_') = item.Properties.VariableNames;
if (isempty(name))
    txt = map2json(name, st, level, opt);
else
    temp = struct(name, struct());
    temp.(name) = st;
    txt = map2json(name, temp.(name), level, opt);
end

%% -------------------------------------------------------------------------
function txt = matdata2json(mat, level, opt)

ws = opt.ws_;
tab = ws.tab;
nl = ws.newline;
isnest = opt.nestarray;
format = opt.formatversion;
isnum2cell = opt.num2cell_;

if (~isvector(mat) && isnest == 1)
    if (format > 1.9 && isnum2cell == 0)
        mat = permute(mat, ndims(mat):-1:1);
    end
    opt.num2cell_ = 1;
    opt.singletcell = 0;
    txt = cell2json('', num2cell(mat, 1), level - 1, opt);
    return
elseif (isvector(mat) && isnum2cell == 1)
    mat = mat(:).';
end

if (size(mat, 1) == 1)
    pre = '';
    post = '';
    level = level - 1;
else
    pre = [ws.array(1), nl];
    post = [nl, opt.pads_{level - 1 + 1}, ws.array(2)];
end

if (isempty(mat))
    if (opt.emptyarrayasnull)
        txt = 'null';
    else
        txt = ws.array;
    end
    return
end

% Pre-check for special values to avoid unnecessary regexprep later
hasInf = any(isinf(mat(:)));
hasNaN = any(isnan(mat(:)));

exact = {};
if (isinteger(mat))
    floatformat = opt.intformat;
    if ((isa(mat, 'int64') || isa(mat, 'uint64')) && ...
        (any(mat(:) > 9007199254740992) || any(mat(:) < -9007199254740992)))
        exact = int64str_(permute(mat, ndims(mat):-1:1));  % (beyond 2^53: '%.0f' rounds them)
        floatformat = '%s';
    end
else
    floatformat = opt.floatformat;
end

ncols = size(mat, 2);
if (numel(mat) == 1 && opt.singletarray == 0 && level > 0)
    formatstr = [repmat([floatformat ','], 1, ncols - 1), floatformat, sprintf(',%s', nl)];
else
    formatstr = [ws.array(1), repmat([floatformat ','], 1, ncols - 1), floatformat, ws.array(2), ',', nl];
end
if (size(mat, 1) > 1 && opt.arrayindent == 1)
    formatstr = [opt.pads_{level + 1}, formatstr];
end

if (isempty(exact))
    txt = sprintf(formatstr, permute(mat, ndims(mat):-1:1));
else
    txt = sprintf(formatstr, exact{:});
end
txt(end - length(nl):end) = [];

if (islogical(mat) && (numel(mat) == 1 || opt.parselogical == 1))
    txt = strrep(strrep(txt, '1', 'true'), '0', 'false');
end

txt = [pre, txt, post];

% Only run replacement if special values exist
if (hasInf)
    txt = regexprep(txt, '([-+]*)Inf', opt.inf);
end
if (hasNaN)
    txt = strrep(txt, 'NaN', opt.nan);
end

%% -------------------------------------------------------------------------
function s = int64str_(x)
% the exact decimal texts of int64 or uint64 values x (sprintf prints them through a double:
% '%.0f' rounds those beyond 2^53, and Octave's '%d' those of uint64 beyond 2^63)
s = cell(1, numel(x));
x = x(:)';
if (isa(x, 'int64'))
    for i = 1:numel(x)
        s{i} = sprintf('%d', x(i));
    end
    return
end
big = x > uint64(intmax('int64'));
for i = find(~big)
    s{i} = sprintf('%d', int64(x(i)));
end
for i = find(big)
    % x = q * 1e10 + r, q (< 1.9e9) and r (< 1e10) exact as doubles; the double estimate of q
    % is off by at most one, and uint64 products and differences are exact (they saturate)
    q = uint64(floor(double(x(i)) / 1e10));
    while (q * uint64(1e10) > x(i))
        q = q - 1;
    end
    r = x(i) - q * uint64(1e10);
    while (r >= uint64(1e10))
        q = q + 1;
        r = r - uint64(1e10);
    end
    s{i} = sprintf('%.0f%010.0f', double(q), double(r));
end

%% -------------------------------------------------------------------------
function txt = any2json(name, item, level, opt)
st = containers.Map();
st('_DataInfo_') = struct('MATLABObjectName', name, 'MATLABObjectClass', class(item), 'MATLABObjectSize', size(item));
st('_ByteStream_') = char(base64encode(getByteStreamFromArray(item)));

if (isempty(name))
    txt = map2json(name, st, level, opt);
else
    temp = struct(name, struct());
    temp.(name) = st;
    txt = map2json(name, temp.(name), level, opt);
end

%% -------------------------------------------------------------------------
function s = ziptypejson_(dozip)
% _ArrayZipType_ as JSON text: the codec's name, or the list of several
if (iscell(dozip) && numel(dozip) > 1)
    s = ['[' strjoin(cellfun(@(m) ['"' lower(char(m)) '"'], dozip, 'UniformOutput', false), ',') ']'];
else
    s = ['"' lower(char(dozip)) '"'];
end

%% -------------------------------------------------------------------------
function [compfun, encodeparam] = zipcodec_(dozip, fulldata, opt)
% the compressing function (and its arguments) of a Compression option: one codec, or several
% (a list: applied from the last to the first; a label codec only as the first applied)
encodeparam = {};
if (ischar(dozip) && ~strncmp(dozip, 'blosc2', 6))
    compfun = str2func([dozip 'encode']);   % one codec (the common case)
    return
end
names = dozip;
if (ischar(names) || isa(names, 'string'))
    names = cellstr(names);
end
names = cellfun(@(m) lower(char(m)), reshape(names, 1, []), 'UniformOutput', false);
blosc2param = {};
if (any(~cellfun(@isempty, regexp(names, '^blosc2', 'once'))))
    blosc2param = {'nthread', jsonopt('nthread', 1, opt), 'shuffle', jsonopt('shuffle', 1, opt), ...
                   'typesize', jsonopt('typesize', length(typecast(fulldata(1), 'uint8')), opt)};
end
encodeparam = {};
if (numel(names) > 1)
    if (any(ismember(names(1:end - 1), {'labelac', 'slabelac'})) || any(~cellfun(@isempty, regexp(names(1:end - 1), '^blosc2', 'once'))))
        error('labelac, slabelac and blosc2 can only be the first codec applied (the last in the list)');
    end
    compfun = @(b, varargin) zipchain_(b, names, blosc2param, varargin{:});
elseif (~isempty(regexp(names{1}, '^blosc2', 'once')))
    compfun = @blosc2encode;
    encodeparam = [names(1), blosc2param];
else
    compfun = str2func([names{1} 'encode']);
end

%% -------------------------------------------------------------------------
function z = zipchain_(z, names, blosc2param, varargin)
% bytes through several codecs, from the last in the list to the first (varargin: the label
% codec's arguments, when it is the last)
z = reshape(uint8(z), 1, []);
for k = numel(names):-1:1
    if (~isempty(regexp(names{k}, '^blosc2', 'once')))
        z = blosc2encode(z, names{k}, blosc2param{:});
    elseif (k == numel(names) && any(strcmp(names{k}, {'labelac', 'slabelac'})))
        z = feval([names{k} 'encode'], z, varargin{:});
    else
        z = feval([names{k} 'encode'], z);
    end
    z = reshape(uint8(z), 1, []);
end

%% -------------------------------------------------------------------------
function tf = islabelzip_(dozip)
% whether the codec applied first (the last of a list) is a label codec
if (iscell(dozip))
    dozip = dozip{end};
end
tf = any(strcmpi(char(dozip), {'labelac', 'slabelac'}));

%% -------------------------------------------------------------------------
function s = zipjsontext_(z, method)
% a compressed payload as JSON text: its Base64, unless the codec's output is text already
% ("base64", the last applied, i.e. the first of a list: stored as it is)
if (iscell(method))
    method = method{1};
end
if (strcmpi(method, 'base64'))
    s = char(reshape(z, 1, []));
else
    s = char(base64encode(z));
end

%% -------------------------------------------------------------------------
%  Optimized escapejsonstring - use strrep instead of regexprep when possible
%% -------------------------------------------------------------------------
function newstr = escapejsonstring(str, varargin)
newstr = str;
if (isempty(str))
    return
end

% Quick ASCII check - if all printable ASCII and no special chars, return early
% This is the fast path for most strings
byteval = uint8(str);
if (all(byteval >= 32 & byteval <= 126))
    % Check for characters that need escaping
    if (~any(byteval == 34 | byteval == 92))  % 34 = '"', 92 = '\'
        return
    end
end

% Use strrep for common cases (much faster than regexprep)
% Order matters: escape backslash first
newstr = strrep(newstr, '\', '\\');
newstr = strrep(newstr, '"', '\"');
newstr = strrep(newstr, sprintf('\b'), '\b');
newstr = strrep(newstr, sprintf('\f'), '\f');
newstr = strrep(newstr, sprintf('\n'), '\n');
newstr = strrep(newstr, sprintf('\r'), '\r');
newstr = strrep(newstr, sprintf('\t'), '\t');

% Handle unicode escape sequences - restore \\uXXXX to \uXXXX
% Only process if string is long enough and contains backslashes
if (length(newstr) >= 6 && any(newstr == '\'))
    % Try fast path first (works in MATLAB and newer Octave with valid UTF-8)
    try
        idx = strfind(newstr, '\\u');
        if (~isempty(idx))
            newstr = regexprep(newstr, '\\\\(u[0-9a-fA-F]{4})', '\\$1');
        end
    catch
        % Fallback for Octave with invalid UTF-8: use vectorized byte operations
        newstr = escapejsonstring_unicode_fix(newstr);
    end
end

% the other control characters, which JSON has no short escape for (no \a or \v) and does not
% allow unescaped: \u00XX (after the step above, which would take a backslash before one)
ctrl = unique(double(newstr(newstr < 32)));
for c = reshape(ctrl, 1, [])
    newstr = strrep(newstr, char(c), sprintf('\\u%04x', c));
end

%% -------------------------------------------------------------------------
%  Vectorized unicode escape fix for non-UTF8 safe strings (Octave compatibility)
%% -------------------------------------------------------------------------
function newstr = escapejsonstring_unicode_fix(str)
% Replace \\uXXXX with \uXXXX using vectorized operations
bytes = uint8(str);
len = length(bytes);

if (len < 6)
    newstr = str;
    return
end

% Find all positions where '\\u' occurs (bytes: 92 92 117)
% Use vectorized comparison
matches = (bytes(1:end - 2) == 92) & (bytes(2:end - 1) == 92) & (bytes(3:end) == 117);
positions = find(matches);

if (isempty(positions))
    newstr = str;
    return
end

% Filter positions that have valid hex digits following
hexchars = uint8('0123456789abcdefABCDEF');
validpos = [];
for i = 1:length(positions)
    p = positions(i);
    if (p + 6 <= len)
        if (all(ismember(bytes(p + 3:p + 6), hexchars)))
            validpos(end + 1) = p; %#ok<AGROW>
        end
    end
end

if (isempty(validpos))
    newstr = str;
    return
end

% Build result by removing extra backslashes at valid positions
% Create mask of bytes to keep (remove first backslash of each \\uXXXX)
keep = true(1, len);
keep(validpos) = false;
newstr = char(bytes(keep));

%% -------------------------------------------------------------------------
function out = utf8char_(item, isoctave)
% The char data of a compressed string, as the JData spec has char: 8-bit,
% the UTF-8 bytes of the text. Octave's chars are those bytes already; in
% MATLAB each row's UTF-16 text becomes its UTF-8 bytes (codes 0-255, so
% nothing is cut to a byte). [] when the rows' byte lengths differ (then
% written as strings)
% (an N-D array: each item(i,:,k,...) is a row)
out = item;
if (isoctave || isempty(item) || all(item(:) < 128))
    return
end
sz = size(item);
order = [1, 3:numel(sz), 2];
flat = reshape(permute(item, order), [], sz(2));
rows = cell(size(flat, 1), 1);
for i = 1:size(flat, 1)
    rows{i} = unicode2native(flat(i, :), 'UTF-8');
end
len = cellfun('length', rows);
if (any(len ~= len(1)))
    out = [];
    return
end
out = char(ipermute(reshape(vertcat(rows{:}), [sz(1), sz(3:end), len(1)]), order));
