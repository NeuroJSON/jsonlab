function [data, mmap] = loadjson(fname, varargin)
%
% data=loadjson(fname,opt)
%    or
% [data, mmap]=loadjson(fname,'param1',value1,'param2',value2,...)
%
% parse a JSON (JavaScript Object Notation) file or string and return a
% matlab data structure with optional memory-map (mmap) table
%
% authors:Qianqian Fang (q.fang <at> neu.edu)
% created on 2011/09/09, including previous works from
%
%         Nedialko Krouchev: http://www.mathworks.com/matlabcentral/fileexchange/25713
%            created on 2009/11/02
%         François Glineur: http://www.mathworks.com/matlabcentral/fileexchange/23393
%            created on  2009/03/22
%         Joel Feenstra:
%         http://www.mathworks.com/matlabcentral/fileexchange/20565
%            created on 2008/07/03
%
% input:
%      fname: input file name; if fname contains "{}" or "[]", fname
%             will be interpreted as a JSON string
%      opt: (optional) a struct to store parsing options, opt can be replaced by
%           a list of ('param',value) pairs - the param string is equivalent
%           to a field in opt. opt can have the following
%           fields (first in [.|.] is the default)
%
%           Raw [0|1]: if set to 1, loadjson returns the raw JSON string
%           SimplifyCell [1|0]: if set to 1, loadjson will call cell2mat
%                         for each element of the JSON data, and group
%                         arrays based on the cell2mat rules.
%           FastArrayParser [1|0 or integer]: if set to 1, use a
%                         speed-optimized array parser when loading an
%                         array object. The fast array parser may
%                         collapse block arrays into a single large
%                         array similar to rules defined in cell2mat; 0 to
%                         use a legacy parser; if set to a larger-than-1
%                         value, this option will specify the minimum
%                         dimension to enable the fast array parser. For
%                         example, if the input is a 3D array, setting
%                         FastArrayParser to 1 will return a 3D array;
%                         setting to 2 will return a cell array of 2D
%                         arrays; setting to 3 will return to a 2D cell
%                         array of 1D vectors; setting to 4 will return a
%                         3D cell array.
%           UseMap [0|1]: if set to 1, loadjson uses a containers.Map to
%                         store map objects; otherwise use a struct object
%           ShowProgress [0|1]: if set to 1, loadjson displays a progress bar.
%           ParseStringArray [0|1]: if set to 0, loadjson converts "string arrays"
%                         (introduced in MATLAB R2016b) to char arrays; if set to 1,
%                         loadjson skips this conversion.
%           FormatVersion [3|float]: set the JSONLab format version; since
%                         v2.0, JSONLab uses JData specification Draft 1
%                         for output format, it is incompatible with all
%                         previous releases; if old output is desired,
%                         please set FormatVersion to 1.9 or earlier.
%           Encoding ['']: json file encoding. Support all encodings of
%                         fopen() function
%           ObjectID [0|integer or list]: if set to a positive number,
%                         it returns the specified JSON object by index
%                         in a multi-JSON document; if set to a vector,
%                         it returns a list of specified objects.
%           JDataDecode [1|0]: if set to 1, call jdatadecode to decode
%                         JData structures defined in the JData
%                         Specification.
%           BuiltinJSON [0|1]: if set to 1, this function attempts to call
%                         jsondecode, if presents (MATLAB R2016b or Octave
%                         6) first. If jsondecode does not exist or failed,
%                         this function falls back to the jsonlab parser
%           DataReplace [1|0]: if set to 1 (default), the values an in-place
%                         update moved after the document (JData _DataReplace_
%                         stubs and their replacement records) are put back in
%                         their places and the records are not returned as roots;
%                         see jdreplace
%           MmapOnly [0|1]: if set to 1, this function only returns mmap
%           MMapInclude 'str1' or  {'str1','str2',..}: if provided, the
%                         returned mmap will be filtered by only keeping
%                         entries containing any one of the string patterns
%                         provided in a cell
%           MMapExclude 'str1' or  {'str1','str2',..}: if provided, the
%                         returned mmap will be filtered by removing
%                         entries containing any one of the string patterns
%                         provided in a cell
%           WebOptions {'Username', ..}: additional parameters for urlread
%
%           Backend ['auto'|'mex'|'m']: 'auto' uses the compiled jdai MEX
%                         backend (from the jdai library) when it is on the
%                         path and handles the options, else this file's
%                         code; 'mex' requires jdai; 'm' never uses it
%
% output:
%      dat: a cell array, where {...} blocks are converted into cell arrays,
%           and [...] are converted to arrays
%      mmap: (optional) a cell array as memory-mapping table in the form of
%             {{jsonpath1,[start,length,<whitespace_pre>]},
%              {jsonpath2,[start,length,<whitespace_pre>]}, ...}
%           where jsonpath_i is a string in the JSONPath [1,2] format, and
%           "start" is an integer referring to the offset from the beginning
%           of the stream, and "length" is the JSON object string length.
%           An optional 3rd integer "whitespace_pre" may appear to record
%           the preceding whitespace length in case expansion of the data
%           record is needed when using the mmap.
%
%           The format of the mmap table returned from this function
%           follows the JSON-Mmap Specification Draft 1 [3] defined by the
%           NeuroJSON project, see https://neurojson.org/jsonmmap/draft1/
%
%           Memory-mapping table (mmap) is useful when fast reading/writing
%           specific data records inside a large JSON file without needing
%           to load/parse/overwrite the entire file.
%
%           The JSONPath keys used in mmap is largely compatible to the
%           upstream specification defined in [1], with a slight extension
%           to handle concatenated JSON files.
%
%           In the mmap jsonpath key, a '$' denotes the root object, a '.'
%           denotes a child of the preceding element; '.key' points to the
%           value segment of the child named "key" of the preceding
%           object; '[i]' denotes the (i+1)th member of the preceding
%           element, which must be an array. For example, a key
%
%           $.obj1.obj2[0].obj3
%
%           defines the memory-map of the "value" section in the below
%           hierarchy:
%             {
%                "obj1":{
%                    "obj2":[
%                       {"obj3":value},
%                       ...
%                    ],
%                    ...
%                 }
%             }
%           Please note that "value" can be any valid JSON value, including
%           an array, an object, a string or numerical value.
%
%           To handle concatenated JSON objects (including ndjson,
%           http://ndjson.org/), such as
%
%             {"root1": {"obj1": ...}}
%             ["root2", value1, value2, {"obj2": ...}]
%             {"root3": ...}
%
%           we use '$' or '$0' for the first root-object, and '$1' refers
%           to the 2nd root object (["root2",...]) and '$2' refers to the
%           3rd root object, and so on. Please note that this syntax is an
%           extension from the JSONPath documentation [1,2]
%
%           [1] https://goessner.net/articles/JsonPath/
%           [2] http://jsonpath.herokuapp.com/
%           [3] https://neurojson.org/jsonmmap/draft1/
%
% examples:
%      dat=loadjson('{"obj":{"string":"value","array":[1,2,3]}}')
%      dat=loadjson(['examples' filesep 'example1.json'])
%      [dat, mmap]=loadjson(['examples' filesep 'example1.json'],'SimplifyCell',0)
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

opt = varargin2struct(varargin{:});
webopt = jsonopt('WebOptions', {}, opt);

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

% the compiled backend (the jdai MEX file, from the jdai library) when it is on the path: the same result,
% much faster; options it does not handle, and any error, fall back to the code below
backend = lower(jsonopt('Backend', 'auto', opt));
if (~strcmp(backend, 'm') && exist('jdai_mex', 'file') == 3 && ...
    isempty(regexpi(fname, '^\s*(http|https|ftp|file)://', 'once')))
    try
        if (nargout > 1)
            [data, needdecode, mmap] = jdai.loadjson(fname, opt);   % with the JSON-Mmap table
        else
            [data, needdecode] = jdai.loadjson(fname, opt);
        end
        if (needdecode && jsonopt('JDataDecode', 1, opt) == 1)
            try
                data = jdatadecode(data, 'Base64', 1, 'Recursive', 1, opt);
            catch ME
                % as below: the raw data, with a warning (an engine without categorical, ...)
                warning(['Failed to decode embedded JData annotations, ' ...
                         'return raw JSON data\n\njdatadecode error: %s\n%s\n'], ME.identifier, ME.message);
            end
        end
        return
    catch err
        clear data mmap;                % the code below starts afresh
        if (strcmp(backend, 'mex'))
            rethrow(err);
        end
    end
end

if (~isempty(regexp(fname, '^\s*[\[\{][\s\S]*[\]\}]\s*$', 'once')) || (~isempty(fname) && all(isspace(fname))) || ...
    ~isempty(regexp(fname, '^\s*"[\s\S]*"\s*$', 'once')) || ...  % a string as the root value
    (~isempty(regexp(fname, '^\s*(true|false|null|-?\d+(\.\d+)?([eE][+-]?\d+)?)\s*$', 'once')) && isempty(dir(fname))))
    jsonstring = fname;  % JSON text (blanks only: no value), not a file name
elseif (regexpi(fname, '^\s*(http|https|ftp|file)://'))
    if (jsonopt('Header', 0, opt))
        [status, jsonstring] = system(['curl --globoff --head "' shellsafeurl_(fname) '"']);
        jsonstring = regexp(jsonstring, '\[\d+[a-z]*([^\n]+)\[\d+[a-z]*:\s*([^\r\n]*)', 'tokens');
    else
        jsonstring = urlread(fname, webopt{:});
    end
elseif (exist(fname, 'file') && ~exist(fname, 'dir'))
    try
        encoding = jsonopt('Encoding', '', opt);
        if (isempty(encoding))
            jsonstring = fileread(fname);
        else
            fid = fopen(fname, 'r', 'n', encoding);
            jsonstring = fread(fid, '*char')';
            fclose(fid);
        end
    catch
        try
            jsonstring = urlread(fname, webopt{:});
        catch
            jsonstring = urlread(['file://', fullfile(pwd, fname)]);
        end
    end
else
    error('input file does not exist');
end

if (jsonopt('Raw', 0, opt) || jsonopt('Header', 0, opt))
    data = jsonstring;
    if (nargout > 1)
        mmap = {};
    end
    return
end

if (jsonopt('BuiltinJSON', 0, opt) && exist('jsondecode', 'builtin'))
    try
        newstring = regexprep(jsonstring, '[\r\n]', '');
        newdata = jsondecode(newstring);
        newdata = jdatadecode(newdata, 'Base64', 1, 'Recursive', 1, varargin{:});
        data = newdata;
        return
    catch
        warning('built-in jsondecode function failed to parse the file, fallback to loadjson');
    end
end

objid = jsonopt('ObjectID', 0, opt);
opt.mmaponly = jsonopt('MmapOnly', 0, opt);
fastok = false;
jddone = false;
% JData annotations are members named _Name_ (or x0x5F_Name_, x_Name_): without one in the text
% there is nothing to decode (searched once: a regexp over a long text is not free)
hasjdkey = ~isempty(regexp(jsonstring, '"(?:x0x5F|x)?_[A-Za-z]\w*_"\s*:', 'once'));
if (nargout <= 1 && jsonopt('MmapOnly', 0, opt) == 0 && jsonopt('FastArrayParser', 1, opt) == 1 && ...
    jsonopt('ParseStringArray', 0, opt) == 0 && jsonopt('FormatVersion', 3, opt) > 1.9 && ...
    jsonopt('ShowProgress', 0, opt) == 0)
    fopt = opt;
    fopt.simplifycell = jsonopt('SimplifyCell', 1, opt);
    fopt.simplifycellarray = jsonopt('SimplifyCellArray', fopt.simplifycell, opt);
    fopt.formatversion = jsonopt('FormatVersion', 3, opt);
    fopt.fastarrayparser = 1;
    fopt.parsestringarray = 0;
    fopt.usemap = jsonopt('UseMap', 0, opt);
    fopt.mmaponly = 0;
    fopt.jsonpath_ = '$';
    % JData annotations decoded while the values are built, each subtree that holds one on its own
    % (the rest is not walked); not with _DataReplace_ records, which are put back first
    fopt.jdanchor_ = jsonopt('JDataDecode', 1, opt) == 1 && max(objid) == 0 && hasjdkey && ...
        isempty(strfind(jsonstring, '"_DataReplace_"'));
    [data, fastok, jddone] = fastparse_(jsonstring, fopt);
    opt.simplifycell = fopt.simplifycell;            % (for jdreplace below)
    opt.simplifycellarray = fopt.simplifycellarray;
    needmmap = false;
    if (fastok && ~isempty(data))
        maxobjid = max(objid);
        if (maxobjid > 0 && maxobjid < numel(data))
            data = data(1:maxobjid);
        end
    end
end
if (~fastok)
    inputlen = length(jsonstring);
    inputstr = jsonstring;

    % OPTIMIZATION: Precompute next non-whitespace position lookup table
    ws = (inputstr == ' ' | inputstr == char(9) | inputstr == char(10) | inputstr == char(13));
    nonws_idx = find(~ws);
    if ~isempty(nonws_idx)
        marker = repmat(inputlen + 1, 1, inputlen);
        marker(nonws_idx) = nonws_idx;
        if (exist('cummin', 'builtin'))
            cummin_ = @cummin;
        else
            cummin_ = @(x) arrayfun(@(i) min(x(1:i)), 1:length(x));
        end
        opt.next_nonws_ = fliplr(cummin_(fliplr(marker)));
    else
        opt.next_nonws_ = repmat(inputlen + 1, 1, inputlen);
    end
    opt.inputlen_ = inputlen;
    opt.utf8bytes_ = exist('OCTAVE_VERSION', 'builtin') ~= 0;   % Octave's char holds UTF-8 bytes

    % Precompute array tokens for fast array parsing
    arraytokenidx = find(inputstr == '[' | inputstr == ']');
    arraytoken = inputstr(arraytokenidx);

    % String delimiters and escape chars identified to improve speed:
    esc = find(inputstr == '"' | inputstr == '\');

    opt.arraytoken_ = arraytoken;
    opt.arraytokenidx_ = arraytokenidx;
    opt.simplifycell = jsonopt('SimplifyCell', 1, opt);
    opt.simplifycellarray = jsonopt('SimplifyCellArray', opt.simplifycell, opt);
    opt.formatversion = jsonopt('FormatVersion', 3, opt);
    opt.fastarrayparser = jsonopt('FastArrayParser', 1, opt);
    opt.parsestringarray = jsonopt('ParseStringArray', 0, opt);
    opt.usemap = jsonopt('UseMap', 0, opt);
    opt.arraydepth_ = 1;
    opt.mmaponly = jsonopt('MmapOnly', 0, opt);

    if (jsonopt('ShowProgress', 0, opt) == 1)
        opt.progressbar_ = waitbar(0, 'loading ...');
    end

    objid = jsonopt('ObjectID', 0, opt);
    maxobjid = max(objid);
    if (maxobjid == 0)
        maxobjid = inf;
    end
    opt.jsonpath_ = '$';
    needmmap = (nargout > 1 || opt.mmaponly);
    if needmmap
        mmap = {};
    end
    if isempty(nonws_idx)
        data = [];
        inputlen = 0;
    end

    jsoncount = 1;
    pos = 1;
    index_esc = 1;
    next_nonws = opt.next_nonws_;

    while pos <= inputlen
        % Inline next_char
        pos = next_nonws(pos);
        if (pos > inputlen)  % blanks after the last root value
            break
        end
        cc = inputstr(pos);

        switch cc
            case '{'
                if needmmap
                    mmap{end + 1} = {opt.jsonpath_, [pos, 0, mmap_before(inputstr, pos)]};
                    [data{jsoncount}, pos, index_esc, newmmap] = parse_object(inputstr, pos, esc, index_esc, opt);
                    if (pos < 0)
                        opt.usemap = 1;
                        [data{jsoncount}, pos, index_esc, newmmap] = parse_object(inputstr, -pos, esc, index_esc, opt);
                    end
                    mmap{end}{2}(2) = mmap_length(inputstr, mmap{end}{2}(1), pos);
                    mmap = [mmap(:); newmmap(:)];
                else
                    [data{jsoncount}, pos, index_esc] = parse_object(inputstr, pos, esc, index_esc, opt);
                    if (pos < 0)
                        opt.usemap = 1;
                        [data{jsoncount}, pos, index_esc] = parse_object(inputstr, -pos, esc, index_esc, opt);
                    end
                end
            case '['
                if needmmap
                    mmap{end + 1} = {opt.jsonpath_, [pos, 0, mmap_before(inputstr, pos)]};
                    [data{jsoncount}, pos, index_esc, newmmap] = parse_array(inputstr, pos, esc, index_esc, opt);
                    mmap{end}{2}(2) = mmap_length(inputstr, mmap{end}{2}(1), pos);
                    mmap = [mmap(:); newmmap(:)];
                else
                    [data{jsoncount}, pos, index_esc] = parse_array(inputstr, pos, esc, index_esc, opt);
                end
            otherwise  % a string, number, true/false or null as the root (RFC 8259)
                if needmmap
                    mmap{end + 1} = {opt.jsonpath_, [pos, 0, mmap_before(inputstr, pos)]};
                    [data{jsoncount}, pos, index_esc] = parse_value(inputstr, pos, esc, index_esc, opt);
                    mmap{end}{2}(2) = mmap_length(inputstr, mmap{end}{2}(1), pos);
                else
                    [data{jsoncount}, pos, index_esc] = parse_value(inputstr, pos, esc, index_esc, opt);
                end
        end
        if jsoncount >= maxobjid
            break
        end
        opt.jsonpath_ = sprintf('$%d', jsoncount);
        jsoncount = jsoncount + 1;
    end

end

if (length(objid) > 1 || min(objid) > 1)
    data = data(objid(objid <= length(data)));
end

jsoncount = length(data);
if (jsoncount == 1 && iscell(data))
    data = data{1};
end
if needmmap
    mmap = mmap';
    mmap = filterjsonmmap(mmap, jsonopt('MMapExclude', {}, opt), 0);
    mmap = filterjsonmmap(mmap, jsonopt('MMapInclude', {}, opt), 1);
    mmap = cellfun(@(x) {x{1}, x{2}(1:(2 + int8(length(x{2}) >= 3 && (x{2}(3) > 0))))}, mmap, 'UniformOutput', false);
end
if (iscell(data) && jsoncount > 1 && jsonopt('DataReplace', 1, opt) == 1)
    % values moved by in-place updates (JData _DataReplace_ stubs) put back, their records dropped
    data = jdreplace(data, opt);
end
% (without a JData member in the text, the walk over every value is skipped)
if (~(fastok && jddone) && jsonopt('JDataDecode', 1, opt) == 1 && hasjdkey)
    try
        data = jdatadecode(data, 'Base64', 1, 'Recursive', 1, opt);
    catch ME
        warning(['Failed to decode embedded JData annotations, '...
                 'return raw JSON data\n\njdatadecode error: %s\n%s\nCall stack:\n%s\n'], ...
                ME.identifier, ME.message, char(savejson('', ME.stack)));
    end
end
if opt.mmaponly
    data = mmap;
end
if isfield(opt, 'progressbar_')
    close(opt.progressbar_);
end

%% -------------------------------------------------------------------------
%% helper functions
%% -------------------------------------------------------------------------

function [object, pos, index_esc, mmap] = parse_array(inputstr, pos, esc, index_esc, opt)
% JSON array is written in row-major order
needmmap = (nargout > 3);
if needmmap
    mmap = {};
    origpath = opt.jsonpath_;
end

next_nonws = opt.next_nonws_;
inputlen = opt.inputlen_;

% Inline parse_char for '['
pos = next_nonws(pos);
pos = pos + 1;  % skip '['
if pos <= inputlen
    pos = next_nonws(pos);
end

object = cell(0, 1);
arraydepth = opt.arraydepth_;
pbar = -1;
if isfield(opt, 'progressbar_')
    pbar = opt.progressbar_;
end
format = opt.formatversion;

if pos > inputlen
    return
end

cc = inputstr(pos);
endpos = [];
strdone = false;
ragged = false;

if cc ~= ']'
    try
        if opt.fastarrayparser >= 1 && arraydepth >= opt.fastarrayparser
            [endpos, maxlevel] = fast_match_bracket(opt.arraytoken_, opt.arraytokenidx_, pos);
            % a list of plain strings (base64 chunks, labels): split at its quotes, without
            % copying the whole list through regexprep and eval as the general path does
            if ~isempty(endpos) && cc == '"' && opt.parsestringarray == 0
                [object, strdone] = plain_strings_(inputstr, pos, endpos);
                if strdone
                    pos = endpos;
                end
            end
            if ~isempty(endpos) && ~strdone && hasbigint_(inputstr(pos:endpos))
                endpos = [];    % (an integer beyond 2^53: read one by one, exactly)
            end
            if ~isempty(endpos) && ~strdone
                arraystr = ['[' inputstr(pos:endpos)];
                arraystr = sscanf_prep(arraystr);
                if isempty(find(arraystr == '"', 1))
                    % handle 1D array first
                    if maxlevel == 1
                        astr = arraystr(2:end - 1);
                        astr(astr == ' ') = '';
                        [obj, count, errmsg, nextidx] = sscanf(astr, '%f,', [1, inf]);
                        if nextidx >= length(astr) - 1
                            object = obj;
                            pos = endpos;
                            % Inline parse_char for ']'
                            pos = next_nonws(pos);
                            pos = pos + 1;
                            if pos <= inputlen
                                pos = next_nonws(pos);
                            end
                            return
                        end
                    end

                    % for N-D packed array in a nested array construct
                    if maxlevel >= 2 && ~isempty(regexp(arraystr(2:end), '^\s*\[', 'once'))
                        [dims, isndarray, ~, ~, ragged] = nestbracket2dim(arraystr);
                        rowstart = find(arraystr(2:end) == '[', 1) + 1;
                        if rowstart && isndarray
                            [obj, nextidx] = parsendarray(arraystr, dims);
                            if nextidx >= length(arraystr) - 1
                                object = obj;
                                if format > 1.9
                                    object = permute(object, ndims(object):-1:1);
                                end
                                pos = endpos;
                                pos = next_nonws(pos);
                                pos = pos + 1;
                                if pos <= inputlen
                                    pos = next_nonws(pos);
                                end
                                if pbar > 0
                                    waitbar(pos / inputlen, pbar, 'loading ...');
                                end
                                return
                            end
                        end
                    end
                end
            end
        end
        if ~strdone && ~ragged && ~isempty(endpos) && isempty(regexp(arraystr, '[:\(]', 'once')) && evalsafe_(arraystr)
            arraystr = strrep(strrep(arraystr, '[', '{'), ']', '}');
            if opt.parsestringarray == 0
                arraystr = strrep(arraystr, '"', '''');
            end
            object = eval(arraystr);
            if iscell(object)
                object = cellfun(@unescapejsonstring, object, 'UniformOutput', false);
            end
            pos = endpos;
        end
    catch
    end
    if isempty(endpos) || pos ~= endpos
        while 1
            opt.arraydepth_ = arraydepth + 1;
            if needmmap
                opt.jsonpath_ = [origpath sprintf('[%d]', length(object))];
                mmap{end + 1} = {opt.jsonpath_, [pos, 0, mmap_before(inputstr, pos)]};
                [val, pos, index_esc, newmmap] = parse_value(inputstr, pos, esc, index_esc, opt);
                mmap{end}{2}(2) = mmap_length(inputstr, mmap{end}{2}(1), pos);
                mmap = [mmap(:); newmmap(:)];
            else
                [val, pos, index_esc] = parse_value(inputstr, pos, esc, index_esc, opt);
            end
            % Skip whitespace after value
            if pos <= inputlen
                pos = next_nonws(pos);
            end
            object{end + 1} = val;
            if pos > inputlen
                break
            end
            cc = inputstr(pos);
            if cc == ']'
                break
            end
            % Inline parse_char for ','
            pos = pos + 1;
            if pos <= inputlen
                pos = next_nonws(pos);
            end
        end
    end
end

if opt.simplifycell && iscell(object) && ~isempty(object)
    object = unifyints_(object);
    if iscell(object) && (all(cellfun('isclass', object, 'double')) || all(cellfun('isclass', object, 'struct')) || ...
                          all(cellfun('isclass', object, 'int64')) || all(cellfun('isclass', object, 'uint64')))
        if all(cellfun(@(e) isequal(size(object{1}), size(e)), object(2:end)))
            try
                oldobj = object;
                if iscell(object) && length(object) > 1 && ndims(object{1}) >= 2
                    catdim = size(object{1});
                    catdim = ndims(object{1}) - (catdim(end) == 1) + 1;
                    object = cat(catdim, object{:});
                    object = permute(object, ndims(object):-1:1);
                else
                    object = cell2mat(object.')';
                end
                if iscell(oldobj) && isstruct(object) && numel(object) > 1 && opt.simplifycellarray == 0
                    object = oldobj;
                end
            catch
            end
        end
    end
end

% Inline parse_char for ']'
pos = next_nonws(pos);
pos = pos + 1;
if pos <= inputlen
    pos = next_nonws(pos);
end

if pbar > 0
    waitbar(pos / inputlen, pbar, 'loading ...');
end

%% -------------------------------------------------------------------------

function tf = hasbigint_(str)
% an integer literal above 2^53 (9007199254740992), which a double does not hold exactly
tf = false;
if (numel(str) < 16)
    return
end
[t1, t2] = regexp(str, '\d{16,}', 'start', 'end');
for k = 1:numel(t1)
    before = ' ';
    after = ' ';
    if (t1(k) > 1)
        before = str(t1(k) - 1);
    end
    if (t2(k) < numel(str))
        after = str(t2(k) + 1);
    end
    if (any(before == '.eE+') || any(after == '.eE'))
        continue
    end
    digits = str(t1(k):t2(k));
    big = numel(digits) > 16;
    if (numel(digits) == 16)
        d = find(digits ~= '9007199254740992', 1);
        ref = '9007199254740992';
        big = ~isempty(d) && digits(d) > ref(d);
    end
    if (big)
        tf = true;
        return
    end
end

%% -------------------------------------------------------------------------

function num = exactint_(txt, num)
% an integer literal above 2^53 kept exactly: uint64 when positive, int64 when negative (as jdai
% reads them); a number written with a fraction or exponent, or out of range, stays double
if (any(txt == '.' | txt == 'e' | txt == 'E'))
    return
end
neg = (txt(1) == '-');
d = txt(1 + (neg || txt(1) == '+'):end) - '0';
if (isempty(d) || any(d < 0 | d > 9) || numel(d) > 20)
    return
end
v = uint64(0);
lim = intmax('uint64');
for k = 1:numel(d)
    dk = uint64(d(k));
    if (v > idivide(lim - dk, uint64(10)))
        return                          % (beyond uint64)
    end
    v = v * 10 + dk;
end
if (v <= uint64(9007199254740992))
    return
end
if (~neg)
    num = v;
elseif (v == uint64(intmax('int64')) + 1)
    num = intmin('int64');
elseif (v <= uint64(intmax('int64')))
    num = -int64(v);
end

%% -------------------------------------------------------------------------

function object = unifyints_(object)
% a list holding exact big integers (int64/uint64) and other integer-valued numbers: all of one
% integer class, a row when all are numbers, so it becomes one array; doubles again (as any
% other number list) when a value has a fraction or no class holds them all
isbig = cellfun(@(e) isa(e, 'int64') || isa(e, 'uint64'), object);
if (~any(isbig))
    return
end
isnum = cellfun(@(e) (isnumeric(e) && isreal(e) && ~isempty(e)), object);
dbl = ~isbig;
hasu = any(cellfun(@(e) isa(e, 'uint64'), object(isnum)));
hasneg = any(cellfun(@(e) any(e(:) < 0), object(isnum)));
if (hasu && hasneg && all(cellfun(@(e) ~isa(e, 'uint64') || all(e(:) <= intmax('int64')), object(isnum))))
    hasu = false;                       % (uint64 values that int64 holds, with negative ones)
end
if (~all(isnum) || (hasu && hasneg) || ...
    (any(dbl) && ~all(cellfun(@(e) all(e(:) == fix(e(:))) && all(isfinite(e(:))), object(dbl)))))
    if (all(isnum))
        object = cellfun(@double, object, 'UniformOutput', false);
        if (all(cellfun(@isscalar, object)))
            object = reshape([object{:}], 1, []);
        end
    end
    return
end
cls = 'int64';
if (hasu)
    cls = 'uint64';
end
object = cellfun(@(e) cast(e, cls), object, 'UniformOutput', false);
if (all(cellfun(@isscalar, object)))
    object = reshape([object{:}], 1, []);
end

%% -------------------------------------------------------------------------

function [str, pos, index_esc] = parseStr(inputstr, pos, esc, index_esc, opt)
inputlen = opt.inputlen_;
pos = pos + 1;  % skip opening "

% Fast path: find closing quote
while index_esc <= length(esc) && esc(index_esc) < pos
    index_esc = index_esc + 1;
end

% Check if simple string (next special char is a quote, not backslash)
if index_esc <= length(esc) && inputstr(esc(index_esc)) == '"'
    endpos = esc(index_esc);
    str = inputstr(pos:endpos - 1);
    pos = endpos + 1;
    index_esc = index_esc + 1;
    % Handle special values
    if length(str) == 5
        if strcmp(str, '_Inf_')
            str = Inf;
        elseif strcmp(str, '_NaN_')
            str = NaN;
        end
    elseif length(str) == 6 && str(2) == '_' && strcmp(str(2:6), '_Inf_')
        if str(1) == '-'
            str = -Inf;
        elseif str(1) == '+'
            str = Inf;
        end
    end
    return
end

% Slow path: string with escapes
str = '';
while pos <= inputlen
    while index_esc <= length(esc) && esc(index_esc) < pos
        index_esc = index_esc + 1;
    end
    if index_esc > length(esc)
        str = [str inputstr(pos:inputlen)];
        pos = inputlen + 1;
        break
    else
        str = [str inputstr(pos:esc(index_esc) - 1)];
        pos = esc(index_esc);
    end
    nstr = length(str);
    switch inputstr(pos)
        case '"'
            pos = pos + 1;
            if (~isempty(str))
                if (strcmp(str, '_Inf_'))
                    str = Inf;
                elseif (strcmp(str, '-_Inf_'))
                    str = -Inf;
                elseif (strcmp(str, '+_Inf_'))
                    str = Inf;
                elseif (strcmp(str, '_NaN_'))
                    str = NaN;
                end
            end
            return
        case '\'
            if pos + 1 > inputlen
                pos = error_pos('End of file reached right after escape character', inputstr, pos);
            end
            pos = pos + 1;
            switch inputstr(pos)
                case {'"' '\' '/'}
                    str(nstr + 1) = inputstr(pos);
                    pos = pos + 1;
                case {'b' 'f' 'n' 'r' 't'}
                    str(nstr + 1) = sprintf(['\' inputstr(pos)]);
                    pos = pos + 1;
                case 'u'
                    if pos + 4 > inputlen
                        pos = error_pos('End of file reached in escaped unicode character', inputstr, pos);
                    end
                    % \uXXXX (a surrogate pair \uD8xx\uDCxx as one character), decoded here: left as
                    % text it could not be told from an escaped backslash followed by "u..."
                    if ~all(isstrprop(inputstr(pos + 1:pos + 4), 'xdigit'))
                        str = [str '\u'];  % not \uXXXX: kept as text, as the fast parser keeps it
                        pos = pos + 1;
                        continue
                    end
                    cp = hex2dec(inputstr(pos + 1:pos + 4));
                    pos = pos + 5;
                    if cp >= 55296 && cp < 56320 && pos + 5 <= inputlen && inputstr(pos) == '\' && inputstr(pos + 1) == 'u' && ...
                       all(isstrprop(inputstr(pos + 2:pos + 5), 'xdigit'))
                        lo = hex2dec(inputstr(pos + 2:pos + 5));
                        if lo >= 56320 && lo < 57344
                            cp = 65536 + (cp - 55296) * 1024 + (lo - 56320);
                            pos = pos + 6;
                        end
                    end
                    str = [str codepoint_(cp, opt.utf8bytes_)];
            end
        otherwise % should never happen
            str(nstr + 1) = inputstr(pos);
            pos = pos + 1;
    end
end
str = unescapejsonstring(str);
pos = error_pos('End of file while expecting end of inputstr', inputstr, pos);

%% -------------------------------------------------------------------------

function [num, pos] = parse_number(inputstr, pos, inputlen)
startpos = pos;
if inputstr(pos) == '-'
    pos = pos + 1;
end
while pos <= inputlen
    c = inputstr(pos);
    if c >= '0' && c <= '9'
        pos = pos + 1;
    else
        break
    end
end
if pos <= inputlen && inputstr(pos) == '.'
    pos = pos + 1;
    while pos <= inputlen
        c = inputstr(pos);
        if c >= '0' && c <= '9'
            pos = pos + 1;
        else
            break
        end
    end
end
if pos <= inputlen && (inputstr(pos) == 'e' || inputstr(pos) == 'E')
    pos = pos + 1;
    if pos <= inputlen && (inputstr(pos) == '+' || inputstr(pos) == '-')
        pos = pos + 1;
    end
    while pos <= inputlen
        c = inputstr(pos);
        if c >= '0' && c <= '9'
            pos = pos + 1;
        else
            break
        end
    end
end
num = sscanf(inputstr(startpos:pos - 1), '%f', 1);
if (pos - startpos >= 16 && abs(num) >= 2^53)
    num = exactint_(inputstr(startpos:pos - 1), num);
end

%% -------------------------------------------------------------------------

function [val, pos, index_esc, mmap] = parse_value(inputstr, pos, esc, index_esc, opt)
needmmap = (nargout > 3);
if needmmap
    mmap = {};
end

inputlen = opt.inputlen_;

if isfield(opt, 'progressbar_')
    waitbar(pos / inputlen, opt.progressbar_, 'loading ...');
end

ch = inputstr(pos);
if ch == '"'
    [val, pos, index_esc] = parseStr(inputstr, pos, esc, index_esc, opt);
elseif ch == '['
    if needmmap
        [val, pos, index_esc, mmap] = parse_array(inputstr, pos, esc, index_esc, opt);
    else
        [val, pos, index_esc] = parse_array(inputstr, pos, esc, index_esc, opt);
    end
elseif ch == '{'
    if needmmap
        [val, pos, index_esc, mmap] = parse_object(inputstr, pos, esc, index_esc, opt);
    else
        [val, pos, index_esc] = parse_object(inputstr, pos, esc, index_esc, opt);
    end
    if pos < 0
        opt.usemap = 1;
        if needmmap
            [val, pos, index_esc, mmap] = parse_object(inputstr, -pos, esc, index_esc, opt);
        else
            [val, pos, index_esc] = parse_object(inputstr, -pos, esc, index_esc, opt);
        end
    end
elseif ch == '-' || (ch >= '0' && ch <= '9')
    [val, pos] = parse_number(inputstr, pos, inputlen);
elseif ch == 't' && pos + 3 <= inputlen && inputstr(pos + 1) == 'r' && inputstr(pos + 2) == 'u' && inputstr(pos + 3) == 'e'
    val = true;
    pos = pos + 4;
elseif ch == 'f' && pos + 4 <= inputlen && inputstr(pos + 1) == 'a' && inputstr(pos + 2) == 'l' && inputstr(pos + 3) == 's' && inputstr(pos + 4) == 'e'
    val = false;
    pos = pos + 5;
elseif ch == 'n' && pos + 3 <= inputlen && inputstr(pos + 1) == 'u' && inputstr(pos + 2) == 'l' && inputstr(pos + 3) == 'l'
    val = [];
    pos = pos + 4;
else
    error_pos('Value expected at position %d', inputstr, pos);
end

%% -------------------------------------------------------------------------

function [object, pos, index_esc, mmap] = parse_object(inputstr, pos, esc, index_esc, opt)
oldpos = pos;
oldindex_esc = index_esc;
needmmap = (nargout > 3);
if needmmap
    mmap = {};
    origpath = opt.jsonpath_;
end

next_nonws = opt.next_nonws_;
inputlen = opt.inputlen_;

% Inline parse_char for '{'
pos = next_nonws(pos);
pos = pos + 1;
if pos <= inputlen
    pos = next_nonws(pos);
end

usemap = opt.usemap;
if usemap
    object = containers.Map();
else
    object = [];
end

if pos > inputlen
    return
end

cc = inputstr(pos);
if cc ~= '}'
    while 1
        [str, pos, index_esc] = parseStr(inputstr, pos, esc, index_esc, opt);
        if ~usemap && ischar(str) && length(str) > 63   % a long name: re-read the object as a containers.Map
            pos = -oldpos;
            index_esc = oldindex_esc;
            object = [];
            return
        end
        keyname = str;
        if isempty(str) && ~usemap
            str = 'x0x0_';  % empty name is valid in JSON, decodevarname('x0x0_') restores '\0'
        end

        % Inline parse_char for ':'
        if pos <= inputlen
            pos = next_nonws(pos);
        end
        pos = pos + 1;  % skip ':'
        w2 = 0;
        if pos <= inputlen
            oldpos2 = pos;
            pos = next_nonws(pos);
            w2 = pos - oldpos2;
        end

        if needmmap
            opt.jsonpath_ = mmap_member_(origpath, keyname);
            mmap{end + 1} = {opt.jsonpath_, [pos, 0, w2]};
            [val, pos, index_esc, newmmap] = parse_value(inputstr, pos, esc, index_esc, opt);
            mmap{end}{2}(2) = mmap_length(inputstr, mmap{end}{2}(1), pos);
            mmap = [mmap(:); newmmap(:)];
        else
            [val, pos, index_esc] = parse_value(inputstr, pos, esc, index_esc, opt);
        end
        % Skip whitespace after value
        if pos <= inputlen
            pos = next_nonws(pos);
        end

        if usemap
            object = subsasgn(object, struct('type', '()', 'subs', {{str}}), val);
        else
            str = encodevarname(str, opt);
            if length(str) > 63
                pos = -oldpos;
                index_esc = oldindex_esc;
                object = [];
                return
            end
            object.(str) = val;
        end

        if pos > inputlen
            break
        end
        cc = inputstr(pos);
        if cc == '}'
            break
        end
        % Inline parse_char for ','
        pos = pos + 1;
        if pos <= inputlen
            pos = next_nonws(pos);
        end
    end
end

% Inline parse_char for '}'
pos = next_nonws(pos);
pos = pos + 1;
if pos <= inputlen
    pos = next_nonws(pos);
end

%% -------------------------------------------------------------------------

function w = mmap_before(inputstr, pos)
% the JSON-Mmap white space before a value starting at pos: the white-space bytes right before it
% (after the '[' or ',' of a list item, or before a root), as for an object member after its ':'
w = 0;
while pos - w > 1 && (inputstr(pos - w - 1) == ' ' || inputstr(pos - w - 1) == sprintf('\t') || ...
                      inputstr(pos - w - 1) == sprintf('\n') || inputstr(pos - w - 1) == sprintf('\r'))
    w = w + 1;
end

%% -------------------------------------------------------------------------

function len = mmap_length(inputstr, startpos, pos)
% the JSON-Mmap length of a value that starts at startpos and was parsed up to pos: from its first
% to its last significant byte; the white space after it (which the parser moves past) is not part
% of it (JSON-Mmap Specification, Locator vector)
e = min(pos, length(inputstr) + 1) - 1;
while e >= startpos && (inputstr(e) == ' ' || inputstr(e) == sprintf('\t') || inputstr(e) == sprintf('\n') || inputstr(e) == sprintf('\r'))
    e = e - 1;
end
len = e - startpos + 1;

%% -------------------------------------------------------------------------

function pos = error_pos(msg, inputstr, pos)
poShow = max(min([pos - 15 pos - 1 pos pos + 20], length(inputstr)), 1);
if poShow(3) == poShow(2)
    poShow(3:4) = poShow(2) + [0 -1];  % display nothing after
end
msg = [sprintf(msg, pos) ': ' inputstr(poShow(1):poShow(2)) '<e>' inputstr(poShow(3):poShow(4))];
error('JSONLAB:JSON:InvalidFormat', msg);

%% -------------------------------------------------------------------------

function newstr = unescapejsonstring(str)
% the text of a JSON string with its escapes (\" \\ \/ \b \f \n \r \t \uXXXX, surrogate pairs as
% one character) decoded; a backslash that starts no escape is kept
newstr = str;
if iscell(str)
    try
        newstr = cell2mat(cellfun(@(x) cell2mat(x), str(:), 'un', 0));
    catch
    end
end
if ~ischar(str) || isempty(find(str == '\', 1))
    return
end
utf8bytes = exist('OCTAVE_VERSION', 'builtin') ~= 0;
bs = find(str == '\');
parts = cell(1, 2 * numel(bs) + 1);
np = 0;
k = 1;
n = length(str);
simple = struct('q', '"', 'b', char(8), 'f', char(12), 'n', char(10), 'r', char(13), 't', char(9));
for j = 1:numel(bs)
    if bs(j) < k
        continue                % the second backslash of a \\ already taken
    end
    np = np + 1;
    parts{np} = str(k:bs(j) - 1);
    k = bs(j);
    if k == n
        break
    end
    e = str(k + 1);
    switch e
        case {'"', '\', '/'}
            np = np + 1;
            parts{np} = e;
            k = k + 2;
        case {'b', 'f', 'n', 'r', 't'}
            np = np + 1;
            parts{np} = simple.(e);
            k = k + 2;
        case 'u'
            if k + 5 <= n && all(isstrprop(str(k + 2:k + 5), 'xdigit'))
                cp = hex2dec(str(k + 2:k + 5));
                k = k + 6;
                if cp >= 55296 && cp < 56320 && k + 5 <= n && str(k) == '\' && str(k + 1) == 'u' && ...
                   all(isstrprop(str(k + 2:k + 5), 'xdigit'))
                    lo = hex2dec(str(k + 2:k + 5));
                    if lo >= 56320 && lo < 57344
                        cp = 65536 + (cp - 55296) * 1024 + (lo - 56320);
                        k = k + 6;
                    end
                end
                np = np + 1;
                parts{np} = codepoint_(cp, utf8bytes);
            else
                np = np + 1;
                parts{np} = '\';
                k = k + 1;
            end
        otherwise
            np = np + 1;
            parts{np} = '\';
            k = k + 1;
    end
end
np = np + 1;
parts{np} = str(k:end);
newstr = [parts{1:np}];

%% -------------------------------------------------------------------------

function [object, ok] = plain_strings_(inputstr, pos, endpos)
% the items of a JSON array inputstr(pos:endpos) that is a list of strings without escapes
% (endpos at its ']'): a 1xN cell of char, as the eval path gives; ok is false (and the
% general path is used) for anything else, and for strings the parser turns into numbers
object = {};
seg = inputstr(pos:endpos);
ok = ~any(seg == '\');
if ~ok
    return
end
q = find(seg == '"');
nq = numel(q);
if nq < 2 || mod(nq, 2)
    ok = false;
    return
end
mark = zeros(1, numel(seg) + 1);
mark(q(1:2:end) + 1) = 1;              % inside a string: after an opening quote ...
mark(q(2:2:end)) = -1;                 % ... up to its closing one
outside = seg(~cumsum(mark(1:end - 1)) & seg ~= '"');
ok = sum(outside == ',') == nq / 2 - 1 && sum(outside == ']') == 1 && outside(end) == ']' && ...
     all(outside == ',' | outside == ']' | outside == ' ' | outside == char(9) | outside == char(10) | outside == char(13));
if ~ok
    return
end
starts = q(1:2:end) + 1;
lens = q(2:2:end) - starts;
object = cell(1, nq / 2);
for k = 1:nq / 2
    object{k} = seg(starts(k):starts(k) + lens(k) - 1);
    if (lens(k) == 5 || lens(k) == 6) && any(strcmp(object{k}, {'_NaN_', '_Inf_', '-_Inf_', '+_Inf_'}))
        ok = false;                    % "_NaN_" and the like are numbers to the parser
        object = {};
        return
    end
end

%% -------------------------------------------------------------------------

function url = shellsafeurl_(url)
% a URL that cannot break out of the double quotes around it in a shell command (sh or
% cmd.exe): every byte outside the URL characters that are inert there (" ' ` $ \ blanks
% ...) and every % that does not start a %XX escape (cmd.exe's %VAR%) percent-encoded
url = strtrim(url);
if (any(double(url) > 255))
    url = char(unicode2native(url, 'UTF-8'));
end
unsafe = ~ismember(url, ['A':'Z', 'a':'z', '0':'9', '-._~:/?#[]@!*+,;=%&']);
pct = find(url == '%');
for k = pct
    if (k + 2 > length(url) || ~all(ismember(url(k + 1:k + 2), '0123456789ABCDEFabcdef')))
        unsafe(k) = true;
    end
end
if (any(unsafe))
    hex = cellstr(dec2hex(double(url(unsafe)), 2));
    url = num2cell(url);
    url(unsafe) = strcat('%', hex);
    url = [url{:}];
end

%% -------------------------------------------------------------------------

function ok = evalsafe_(str)
% whether an array's text (after sscanf_prep) is safe to hand to eval as a cell literal: no
% single quote and no escaped double quote, so that every " delimits an inert string, and
% outside the strings only numbers, true/false/NaN/Inf, brackets, commas and blanks; a bare
% name there would be called by eval (CWE-95)
ok = false;
if (any(str == '''') || ~isempty(strfind(str, '\"')))
    return
end
rest = regexprep(str, '"[^"]*"', '0');
rest = regexprep(rest, '(?<![\w.])(true|false|NaN|Inf)(?![\w.])', '0');
% (the only letter left is the exponent e/E, which must follow a digit or a decimal point)
ok = isempty(regexp(rest, '[^\d\s,\[\]\.eE+\-]', 'once')) && isempty(regexp(rest, '(^|[^\d\.])[eE]', 'once'));

%% -------------------------------------------------------------------------

function arraystr = sscanf_prep(str)
arraystr = str;
if any(str == '"')
    arraystr = regexprep(arraystr, '"_NaN_"', 'NaN');
    arraystr = regexprep(arraystr, '"([-+]*)_Inf_"', '$1Inf');
end
arraystr(arraystr == char(10) | arraystr == char(13)) = ' ';

%% -------------------------------------------------------------------------

function [obj, nextidx] = parsendarray(arraystr, dims)
astr = arraystr;
astr(astr == '[' | astr == ']' | astr == ',') = ' ';
[obj, count, errmsg, nextidx] = sscanf(astr, '%f', inf);
if nextidx >= length(astr) - 1
    obj = reshape(obj, dims);
    nextidx = length(arraystr) + 1;
end

%% -------------------------------------------------------------------------
function p = mmap_member_(base, key)
% a member's JSON-Mmap path: base.key, or base['key'] when the name is empty or holds
% . [ ] ' or \ (those two escaped with \), as the JSON-Mmap spec requires
if (~isempty(key) && isempty(regexp(key, '[.\[\]''\\]', 'once')))
    p = [base '.' key];
else
    p = [base '[''' regexprep(key, '([''\\])', '\\$1') ''']'];
end

%% -------------------------------------------------------------------------
function c = codepoint_(cp, utf8bytes)
% one Unicode code point as text: UTF-8 bytes (Octave), else UTF-16 code units (MATLAB)
if (utf8bytes)
    if (cp < 128)
        c = char(cp);
    elseif (cp < 2048)
        c = char([192 + floor(cp / 64), 128 + mod(cp, 64)]);
    elseif (cp < 65536)
        c = char([224 + floor(cp / 4096), 128 + mod(floor(cp / 64), 64), 128 + mod(cp, 64)]);
    else
        c = char([240 + floor(cp / 262144), 128 + mod(floor(cp / 4096), 64), 128 + mod(floor(cp / 64), 64), 128 + mod(cp, 64)]);
    end
elseif (cp < 65536)
    c = char(cp);
else
    cp = cp - 65536;
    c = char([55296 + floor(cp / 1024), 56320 + mod(cp, 1024)]);
end

%% -------------------------------------------------------------------------
%% the vectorized parser
%% -------------------------------------------------------------------------

function [data, ok, jddone] = fastparse_(s, opt)
% the roots of JSON text s (a cell, one per root), parsed with whole-array operations: the text
% is tokenized at once (string spans from the unescaped quotes, every number by one sscanf), the
% tree comes from a sort over nesting levels, and arrays are classified in bulk (numeric vectors,
% rectangular N-D numeric arrays and string lists are built without visiting their elements);
% only objects and mixed arrays are assembled one by one. ok is false when the text is not plain
% valid JSON: the caller then uses the element-by-element parser (and its errors)
data = [];
ok = false;
jddone = false;
opt.utf8bytes_ = exist('OCTAVE_VERSION', 'builtin') ~= 0;   % Octave's char holds UTF-8 bytes
s = reshape(s, 1, []);
n = numel(s);
if (n > 2^20)
    % a text that is mostly a few long strings (base64 payloads): the element-by-element parser
    % reads those with regexp, faster than the per-character passes here
    qp = find(s == '"');
    keep = true(size(qp));
    keep(qp > 1) = s(qp(qp > 1) - 1) ~= '\';     % (not an escaped quote)
    qp = qp(keep);
    g = qp(2:2:end) - qp(1:2:end - 1);
    if (sum(g(g > 2^16)) > n / 2)
        return
    end
end

% strings: the quotes not escaped by an odd run of backslashes
isq = (s == '"');
isbs = (s == '\');
hasbs = any(isbs);
if (hasbs)
    qp = find(isq);
    nb = lastidx_(~isbs);                   % the last position, up to each, not a backslash
    pq = qp(qp > 1) - 1;
    run = pq - nb(pq);
    isq(pq(mod(run, 2) == 1) + 1) = false;
end
qp = find(isq);
if (mod(numel(qp), 2))
    return
end
so = qp(1:2:end);
sc = qp(2:2:end);
m = zeros(1, n + 1);
m(so) = 1;
m(sc + 1) = m(sc + 1) - 1;
instr = cumsum(m(1:n)) > 0;                 % inside a string, its quotes included
clear m qp;

% the tokens: structural characters, strings and literals (numbers, true, false, null)
outs = ~instr;
st = outs & (s == '{' | s == '}' | s == '[' | s == ']' | s == ',' | s == ':');
lit = outs & ~st & ~(s == ' ' | s == char(9) | s == char(10) | s == char(13));
litstart = lit & ~[false, lit(1:end - 1)];
tokmask = st | litstart;
tokmask(so) = true;
tp = find(tokmask);
clear tokmask st outs;
ntok = numel(tp);
if (ntok == 0)
    ok = true;
    return
end
ch = s(tp);
tt = zeros(1, ntok);
tt(ch == '{') = 1;
tt(ch == '}') = 2;
tt(ch == '[') = 3;
tt(ch == ']') = 4;
tt(ch == ',') = 5;
tt(ch == ':') = 6;
tt(ch == '"') = 7;
tt(ch == '-' | (ch >= '0' & ch <= '9')) = 8;
tt(ch == 't') = 9;
tt(ch == 'f') = 10;
tt(ch == 'n') = 11;
if (any(tt == 0))
    return
end

% literals: true/false/null spelled out; numbers of number characters, read by one sscanf
tv = zeros(1, ntok);                        % each number token's value
islit = tt >= 8;
if (any(islit))
    ls = find(litstart);
    le = find(lit & ~[lit(2:end), false]);
    len = le - ls + 1;
    lt = tt(islit);
    for k = 9:11
        word = {'true', 'false', 'null'};
        word = word{k - 8};
        j = find(lt == k);
        if (isempty(j))
            continue
        end
        if (any(len(j) ~= numel(word)))
            return
        end
        for c = 2:numel(word)
            if (any(s(ls(j) + c - 1) ~= word(c)))
                return
            end
        end
    end
    j = find(lt == 8);
    if (~isempty(j))
        numrun = false(1, numel(ls));
        numrun(j) = true;
        runid = cumsum(litstart);
        nm = lit;
        nm(lit) = numrun(runid(lit));
        c = s(nm);
        if (any(~((c >= '0' & c <= '9') | c == '-' | c == '+' | c == '.' | c == 'e' | c == 'E')))
            return
        end
        buf = s;
        buf(~nm) = ' ';
        vals = sscanf(buf, '%f');
        clear buf nm runid;
        if (numel(vals) ~= numel(j))
            return
        end
        % an integer beyond 2^53 is read exactly by the element-by-element parser
        big = find(abs(vals) >= 2^53);
        for q = 1:numel(big)
            txt = s(ls(j(big(q))):le(j(big(q))));
            if (~any(txt == '.' | txt == 'e' | txt == 'E'))
                return
            end
        end
        it = find(islit);
        tv(it(j)) = vals;
    end
end
clear lit litstart;

% the strings' text: escapes decoded in place over all strings at once, then one split
cm = instr;
cm(so) = false;
cm(sc) = false;
if (hasbs)
    [s2, cm] = unescapeall_(s, cm, isbs, nb, opt.utf8bytes_);
else
    s2 = s;
end
ck = cumsum(cm);
lens = ck(sc) - ck(so);
if (isempty(so))
    strs = cell(1, 0);
else
    strs = mat2cell(s2(cm), 1, lens);
end
clear s2 ck;
% the strings that are not valid field names as they are (for the keys)
okc = (s >= 'a' & s <= 'z') | (s >= 'A' & s <= 'Z') | (s >= '0' & s <= '9') | s == '_';
cb = cumsum(~okc & instr);
c1 = s(min(so + 1, n));
first = (c1 >= 'a' & c1 <= 'z') | (c1 >= 'A' & c1 <= 'Z') | (c1 == '_' & opt.utf8bytes_);
plainname = (cb(sc - 1) - cb(so)) == 0 & first & lens > 0 & lens <= 63;
clear cb okc;
si = zeros(1, ntok);                        % each string token's index in strs
iss = (tt == 7);
si(iss) = 1:numel(so);
% the strings JSONLab writes for special numbers are numbers
k = find(lens == 5 | lens == 6);
if (~isempty(k))
    sv = [NaN, Inf, -Inf, Inf];
    spec = [strcmp(strs(k), '_NaN_'); strcmp(strs(k), '_Inf_'); strcmp(strs(k), '-_Inf_'); strcmp(strs(k), '+_Inf_')];
    hit = any(spec, 1);
    if (any(hit))
        [w, ~] = find(spec(:, hit));
        it = find(iss);
        it = it(k(hit));
        tt(it) = 8;
        tv(it) = sv(w);
        iss = (tt == 7);
    end
end

% nesting: each token's level; its container is the last opening bracket before it at its level
isopen = (tt == 1 | tt == 3);
isclose = (tt == 2 | tt == 4);
d = cumsum(isopen) - cumsum(isclose);
if (any(d < 0) || d(end) ~= 0)
    return
end
qlev = d;
qlev(isopen) = d(isopen) - 1;
qlev(isclose) = d(isclose) + 1;
oi = find(isopen);
no = numel(oi);
scale = 2 * ntok + 2;
[~, ord] = sort([d(oi) * scale + 2 * oi, qlev * scale + 2 * (1:ntok) + 1]);
iscand = ord <= no;
lastc = lastidx_(iscand);
qtok = ord(~iscand) - no;
cr = lastc(~iscand);
ctok = zeros(1, ntok);
ctok(cr > 0) = oi(ord(cr(cr > 0)));
parent = zeros(1, ntok);
has = ctok > 0;
has(has) = d(ctok(has)) == qlev(qtok(has));
parent(qtok(has)) = ctok(has);
if (any(~has & qlev(qtok) > 0))
    return
end
clear ord iscand lastc qtok cr ctok has qlev;
ci = find(isclose);
mo = parent(ci);                            % the opening bracket each one closes
if (any(mo == 0) || any(tt(mo) + 1 ~= tt(ci)))
    return
end
closeof = zeros(1, ntok);
closeof(mo) = ci;

% the grammar, token by token: what may follow what in an object, an array and at the root
pt = zeros(1, ntok);
pp = parent > 0;
pt(pp) = tt(parent(pp));
prevt = [0, tt(1:end - 1)];
nextt = [tt(2:end), 0];
iskey = iss & nextt == 6;
valend = (tt == 2 | tt == 4 | tt >= 7) & ~iskey;
valstart = (isopen | tt >= 7) & ~iskey;
prevend = [false, valend(1:end - 1)];
nextstart = [valstart(2:end), false];
nextkey = [iskey(2:end), false];
good = (tt == 6 & prevt == 7 & pt == 1 & nextstart) | ...
       (tt == 5 & prevend & ((pt == 3 & nextstart) | (pt == 1 & nextkey))) | ...
       (valstart & ((pt == 3 & (prevt == 3 | prevt == 5)) | (pt == 1 & prevt == 6) | ...
                    (pt == 0 & isopen & (prevt == 0 | prevt == 2 | prevt == 4)))) | ...
       (iskey & pt == 1 & (prevt == 1 | prevt == 5)) | ...
       (tt == 2 & (prevt == 1 | prevend)) | (tt == 4 & (prevt == 3 | prevend));
if (~all(good))
    return
end
clear good prevend nextstart nextkey valend prevt;

% the children of each container, in order
vt = find(valstart & pp);
[pv, o] = sort(parent(vt));
vt = vt(o);
nchild = accumarray(reshape(pv, [], 1), 1, [ntok, 1])';
off = zeros(1, ntok);
off(oi) = cumsum(nchild(oi)) - nchild(oi);
ctype = zeros(1, ntok);                     % the type of each child's container
ctype(vt) = tt(parent(vt));
clear pv o valstart;

% arrays: their direct children, and what their subtrees hold (prefix sums over the tokens)
ai = find(tt == 3);
cnt = @(mask) accumarray(reshape(parent(vt(mask(vt))), [], 1), 1, [ntok, 1])';
nnum = cnt(tt == 8);
nstr = cnt(iss);
narr = cnt(tt == 3);
pre = @(mask) cumsum(mask);
sub = @(cs, c) cs(closeof(c)) - cs(c);
cobj = pre(tt == 1);
cnull = pre(tt == 11);
cempty = pre(tt == 3 & nextt == 4);
% strings that the old eval-based fast path sent to the general one (: ( ' or an escaped ")
badc = cumsum(s == ':' | s == '(' | s == '''' | s == '"');
bads = false(1, ntok);
it = find(iss);
bads(it) = (badc(sc(si(it)) - 1) - badc(so(si(it)))) > 0;
cbad = pre(bads);
clear badc bads;
objfree = sub(cobj, ai) == 0;
plain = objfree & sub(cnull, ai) == 0 & sub(cbad, ai) == 0;
nonempty = nchild(ai) > 0;
hasempty = sub(cempty, ai) > 0;

% bottom-up over levels: heights, and the rectangular numeric N-D arrays (a shape id per array)
lev = d(ai);
h = ones(1, ntok);
nd = false(1, ntok);
sid = zeros(1, ntok);
hmc = zeros(1, ntok);
ndc = zeros(1, ntok);
smin = zeros(1, ntok);
smax = zeros(1, ntok);
base = 0;
for L = max([lev, 0]):-1:1
    A = ai(lev == L);
    h(A) = 1 + hmc(A);
    leaf = narr(A) == 0;
    ok1 = leaf & nnum(A) == nchild(A) & nchild(A) > 0;
    ok2 = ~leaf & narr(A) == nchild(A) & ndc(A) == nchild(A) & smin(A) == smax(A);
    nd(A) = ok1 | ok2;
    key = [nchild(A)', smin(A)' .* ~leaf'];
    if (any(nd(A)))
        An = A(nd(A));
        [~, ~, g] = unique(key(nd(A), :), 'rows');
        sid(An) = base + g(:)';
        base = base + max(g);
    end
    % to the parents that are arrays
    pa = parent(A);
    k = pa > 0;
    k(k) = tt(pa(k)) == 3;
    if (any(k))
        p = pa(k);
        hm = accumarray(p(:), h(A(k))', [ntok, 1], @max)';
        hmc = max(hmc, hm);
        ndc = ndc + accumarray(p(:), double(nd(A(k)))', [ntok, 1])';
        Ak = A(k);
        sv = sid(Ak);
        sv(~nd(Ak)) = -Ak(~nd(Ak));
        smn = accumarray(p(:), sv(:), [ntok, 1], @min)';
        smx = accumarray(p(:), sv(:), [ntok, 1], @max)';
        u = unique(p);
        smin(u) = smn(u);
        smax(u) = smx(u);
    end
end
clear hmc ndc smin smax;

f1 = narr(ai) == 0 & nonempty & nnum(ai) == nchild(ai);   % [1,2,3]: a row vector
f2 = narr(ai) == 0 & nonempty & nstr(ai) == nchild(ai);   % ["a","b"]: a cell of strings
f3 = nd(ai) & h(ai) >= 2;                                 % [[1,2],[3,4]]: an N-D array
del = plain & nonempty & hasempty & ~f1 & ~f2 & ~f3;      % [[1],[]]: the old parser's result
evl = plain & nonempty & ~hasempty & ~f1 & ~f2 & ~f3;     % [[1,2],[3]], [1,true]: nested cells
kind = zeros(1, ntok);                      % 1 vector, 2 strings, 3 N-D, 4 old parser,
kind(ai(f1)) = 1;                           % 5 nested cell (its arrays: 6, raw cells), 7 general
kind(ai(f2)) = 2;
kind(ai(f3)) = 3;
kind(ai(del)) = 4;
kind(ai(evl)) = 5;
kind(ai(kind(ai) == 0)) = 7;
% a nested list of numbers and literals that nestbracket2dim takes for an N-D array (or a ragged
% block that the earlier rules took for one): what the element-by-element parser gives it
c5 = ai(kind(ai) == 5);
if (~isempty(c5))
    c5 = c5(sub(pre(iss), c5) == 0 & tt(c5 + 1) == 3);
    for c = c5
        [~, isnd, ~, ~, rag] = nestbracket2dim(s(tp(c):tp(closeof(c))));
        if (isnd || rag)
            kind(c) = 4;
        end
    end
end
% the arrays inside a nested cell are raw cells: top-down
for L = 2:max([lev, 0])
    A = ai(lev == L);
    pa = parent(A);
    k = pa > 0;
    k(k) = kind(pa(k)) == 5 | kind(pa(k)) == 6;
    % (an item of a nested cell that is a numeric matrix, [[1,2],[3,4]], is one, as before)
    k(k) = ~(kind(pa(k)) == 5 & kind(A(k)) == 3 & h(A(k)) == 2);
    kind(A(k)) = 6;
end
% the tokens inside an N-D array or one left to the old parser are not visited
mk = zeros(1, ntok + 1);
c = ai(kind(ai) == 3 | kind(ai) == 4);
mk(c + 1) = mk(c + 1) + 1;
mk(closeof(c)) = mk(closeof(c)) - 1;
skip = cumsum(mk(1:ntok)) > 0;
clear mk cobj cnull cempty cbad;

% objects: their field names (encodevarname'd), and the objects that are containers.Map
oo = find(tt == 1);
kt = vt(ctype(vt) == 1) - 2;                % the key tokens
keys = strs(si(kt));
fn = keys;
if (~isempty(kt))
    kl = lens(si(kt));
    bad = ~plainname(si(kt)) & kl > 0;
    fn(kl == 0) = {'x0x0_'};
    if (any(bad))
        [u, ~, j] = unique(keys(bad));
        u = cellfun(@encodevarname, u, 'UniformOutput', false);
        fn(bad) = u(j);
    end
    long = kl > 63;
    long(bad) = long(bad) | cellfun('length', fn(bad)) > 63;
else
    long = false(1, 0);
end
usemap = false(1, ntok);
if (~isempty(oo))
    lk = false(1, ntok);
    lk(parent(kt(long) + 2)) = true;        % objects with a name too long for a field
    mk = zeros(1, ntok + 1);
    c = find(lk);
    mk(c) = mk(c) + 1;
    mk(closeof(c) + 1) = mk(closeof(c) + 1) - 1;
    roots = find(isopen & parent == 0);
    r = find(lk(roots), 1);                 % a root object that needs a map: maps from then on
    if (opt.usemap)
        r = 1;
    end
    if (~isempty(r))
        mk(roots(r)) = mk(roots(r)) + 1;
    end
    usemap = cumsum(mk(1:ntok)) > 0;
end
fnt = cell(1, ntok);
fnt(kt + 2) = fn;
% the subtrees to decode JData annotations in: for each object with a JData member, its nearest
% container (itself or up) that is a member value or a root -- what jdatadecode's walk passes to
% itself -- keeping the outermost of those that nest
anchor = false(1, ntok);
if (isfield(opt, 'jdanchor_') && opt.jdanchor_ && ~isempty(kt))
    c1 = s(so(si(kt)) + 1);
    m = find((c1 == '_' | c1 == 'x') & lens(si(kt)) > 2);
    isjd = ~cellfun('isempty', regexp(keys(m), '^(?:x0x5F|x)?_[A-Za-z]\w*_$', 'once'));
    cur = unique(parent(kt(m(isjd)) + 2));
    member = isopen & parent == 0;
    k = isopen & parent > 0;
    member(k) = tt(parent(k)) == 1;
    up = ~member(cur);
    while (any(up))
        cur(up) = parent(cur(up));
        up = ~member(cur);
    end
    cur = unique(cur);
    mk = zeros(1, ntok + 1);
    mk(cur + 1) = mk(cur + 1) + 1;
    mk(closeof(cur)) = mk(closeof(cur)) - 1;
    inside = cumsum(mk(1:ntok)) > 0;
    anchor(cur(~inside(cur))) = true;
end
dopt = [];
keyt = cell(1, ntok);
keyt(kt + 2) = keys;
clear fn keys kl bad long lk;

% the values: leaves first, then the batches, then the containers from the innermost out
V = cell(1, ntok);
k1 = kind == 1;
k2 = kind == 2;
c = find(k1 & ~skip);
if (~isempty(c))
    lv = vt(tt(vt) == 8 & k1(parent(vt)) & ~skip(vt));
    V(c) = mat2cell(tv(lv), 1, nchild(c));
end
c = find(k2 & ~skip);
if (~isempty(c))
    lv = vt(iss(vt) & k2(parent(vt)) & ~skip(vt));
    sv = strs(si(lv));
    sv(lens(si(lv)) == 0) = {''};           % an empty item is 0x0, as the eval-based path gave
    V(c) = mat2cell(sv, 1, nchild(c));
end
inbatch = false(1, ntok);
inbatch(vt) = k1(parent(vt)) | k2(parent(vt));
leaf = vt(~skip(vt) & ~inbatch(vt) & tt(vt) >= 7);
j = leaf(tt(leaf) == 8);
V(j) = num2cell(tv(j));
j = leaf(iss(leaf));
V(j) = strs(si(j));
V(leaf(tt(leaf) == 9)) = {true};
V(leaf(tt(leaf) == 10)) = {false};
V(leaf(tt(leaf) == 11)) = {[]};
clear leaf inbatch strs;

numtok = find(tt == 8);
numord = cumsum(tt == 8);
ctx = [];
todo = oi(~skip(oi) & kind(oi) ~= 1 & kind(oi) ~= 2);
for c = fliplr(todo)
    ch = vt(off(c) + 1:off(c) + nchild(c));
    if (tt(c) == 1)
        if (isempty(ch))
            if (usemap(c))
                V{c} = containers.Map();
            else
                V{c} = [];
            end
        elseif (usemap(c))
            V{c} = containers.Map(keyt(ch), V(ch), 'UniformValues', false);
        else
            try
                V{c} = cell2struct(V(ch), fnt(ch), 2);
            catch
                obj = struct();
                for k = 1:numel(ch)
                    obj.(fnt{ch(k)}) = V{ch(k)};
                end
                V{c} = obj;
            end
        end
        if (anchor(c))
            if (isempty(dopt))
                dopt = jdopt_(opt, tt, parent, vt, off, nchild, fnt, usemap, isopen);
            end
            try
                V{c} = jdatadecode(V{c}, dopt);
            catch
                return                      % the element-by-element parser, and its warning
            end
        end
        continue
    end
    switch kind(c)
        case 3
            dims = [];
            k = c;
            while (tt(k) == 3)
                dims(end + 1) = nchild(k);
                k = k + 1;
            end
            obj = reshape(tv(numtok(numord(c) + 1:numord(closeof(c)))), fliplr(dims));
            V{c} = permute(obj, ndims(obj):-1:1);
        case 4
            if (isempty(ctx))
                ctx = oldparser_(s, opt);
            end
            ie = find(ctx.esc >= tp(c), 1);
            if (isempty(ie))
                ie = numel(ctx.esc) + 1;
            end
            V{c} = parse_array(s, tp(c), ctx.esc, ie, ctx.opt);
        case 6
            V{c} = evalcell_(V(ch));
        case 5
            V{c} = simplifycell_(evalcell_(unwrapcells_(V(ch))), opt);
        otherwise
            if (isempty(ch))
                V{c} = cell(0, 1);
            else
                V{c} = simplifycell_(V(ch), opt);
            end
    end
    if (anchor(c))
        if (isempty(dopt))
            dopt = jdopt_(opt, tt, parent, vt, off, nchild, fnt, usemap, isopen);
        end
        try
            V{c} = jdatadecode(V{c}, dopt);
        catch
            return                      % the element-by-element parser, and its warning
        end
    end
end
data = V(isopen & parent == 0);
ok = true;
jddone = isfield(opt, 'jdanchor_') && opt.jdanchor_;

%% -------------------------------------------------------------------------

function [s, keep] = unescapeall_(s, keep, isbs, nb, utf8bytes)
% the JSON escapes of all strings (keep: their characters) decoded in place: an escape's first
% character is overwritten with what it stands for, the rest dropped from keep; \uXXXX (a
% surrogate pair as one character) as UTF-8 bytes (Octave) or UTF-16 code units (MATLAB). A
% backslash that starts no escape is kept, as unescapejsonstring does
n = numel(s);
b = find(isbs & keep);
run = b - 1 - nb(max(b - 1, 1));
run(b == 1) = 0;
e = b(mod(run, 2) == 0 & b < n);            % the backslashes that start an escape
c = s(e + 1);
simple = 'btnfr"\/';
code = [8 9 10 12 13 34 92 47];
[tf, w] = ismember(c, simple);
s(e(tf) + 1) = char(code(w(tf)));
keep(e(tf)) = false;
u = e(c == 'u' & e + 5 <= n);
if (isempty(u))
    return
end
hx = s(bsxfun(@plus, u(:), 2:5));
hx = reshape(hx, [], 4);
v = double(hx);
isd = hx >= '0' & hx <= '9';
isl = hx >= 'a' & hx <= 'f';
isu = hx >= 'A' & hx <= 'F';
good = all(isd | isl | isu, 2)';
v = (v - 48) .* isd + (v - 87) .* isl + (v - 55) .* isu;
cp = (v * [4096; 256; 16; 1])';
u = u(good);
cp = cp(good);
% surrogate pairs: a high one followed right away by a low one
len = 6 * ones(size(u));
hi = find(cp >= 55296 & cp < 56320);
if (~isempty(hi))
    [isnext, nx] = ismember(u(hi) + 6, u);
    hi = hi(isnext);
    nx = nx(isnext);
    lo = cp(nx) >= 56320 & cp(nx) < 57344;
    hi = hi(lo);
    nx = nx(lo);
    cp(hi) = 65536 + (cp(hi) - 55296) * 1024 + (cp(nx) - 56320);
    len(hi) = 12;
    u(nx) = 0;                              % the low halves: consumed
end
k = u > 0;
u = u(k);
cp = cp(k);
len = len(k);
% the code points' units, written at the escape's start; the rest of the escape dropped
if (utf8bytes)
    nu = 1 + (cp >= 128) + (cp >= 2048) + (cp >= 65536);
    units = zeros(4, numel(cp));
    m = nu == 1;
    units(1, m) = cp(m);
    m = nu == 2;
    units(1:2, m) = [192 + floor(cp(m) / 64); 128 + mod(cp(m), 64)];
    m = nu == 3;
    units(1:3, m) = [224 + floor(cp(m) / 4096); 128 + mod(floor(cp(m) / 64), 64); 128 + mod(cp(m), 64)];
    m = nu == 4;
    units(1:4, m) = [240 + floor(cp(m) / 262144); 128 + mod(floor(cp(m) / 4096), 64); ...
                     128 + mod(floor(cp(m) / 64), 64); 128 + mod(cp(m), 64)];
else
    nu = 1 + (cp >= 65536);
    c2 = cp - 65536;
    units = [cp; zeros(1, numel(cp))];
    m = nu == 2;
    units(:, m) = [55296 + floor(c2(m) / 1024); 56320 + mod(c2(m), 1024)];
end
for j = 1:4
    m = nu >= j;
    if (any(m))
        s(u(m) + j - 1) = char(units(j, m));
    end
end
dropmark = zeros(1, n + 1);
st = u + nu;
en = u + len;
dropmark(st) = dropmark(st) + 1;
dropmark(en) = dropmark(en) - 1;
keep(cumsum(dropmark(1:n)) > 0) = false;

%% -------------------------------------------------------------------------

function dopt = jdopt_(opt, tt, parent, vt, off, nchild, fnt, usemap, isopen)
% jdatadecode's options, resolved once: its prefix as it would detect it from the whole data
% (the member names of a lone root object) unless one is given
args = {};
if (~isfield(opt, 'Prefix') && ~isfield(opt, 'prefix'))
    roots = find(isopen & parent == 0);
    if (numel(roots) == 1 && tt(roots) == 1 && ~usemap(roots) && nchild(roots) > 0)
        f = fnt(vt(off(roots) + 1:off(roots) + nchild(roots)));
        if (any(cellfun(@(x) numel(x) > 6 && strncmp(x, 'x0x5F_', 6) && x(end) == '_', f)))
            args = {'Prefix', 'x0x5F'};
        elseif (any(cellfun(@(x) numel(x) > 2 && x(1) == '_' && x(end) == '_', f)))
            args = {'Prefix', ''};
        end
    end
end
[~, dopt] = jdatadecode(struct(), 'Base64', 1, 'Recursive', 1, opt, args{:});

%% -------------------------------------------------------------------------

function kids = evalcell_(kids)
% the items of a nested list as JSONLab has given them: empty strings 0x0
e = cellfun('isempty', kids);
if (any(e))
    e(e) = cellfun('isclass', kids(e), 'char');
    kids(e) = {''};
end

%% -------------------------------------------------------------------------

function kids = unwrapcells_(kids)
% the items of an eval'd nested list as the eval-based path left them: unescapejsonstring, which
% it ran on each item, joins an item that is a cell of cells ({{1}} as {1}, {{{2,3}}} as {{2,3}})
for k = find(cellfun('isclass', kids, 'cell'))
    try
        kids{k} = cell2mat(cellfun(@(x) cell2mat(x), kids{k}(:), 'un', 0));
    catch
    end
end

%% -------------------------------------------------------------------------

function object = simplifycell_(object, opt)
% a list of values as an array, as the element-by-element parser does: same-size numbers or
% structs concatenated along a new leading dimension
if opt.simplifycell && iscell(object) && ~isempty(object)
    object = unifyints_(object);
    if iscell(object) && (all(cellfun('isclass', object, 'double')) || all(cellfun('isclass', object, 'struct')) || ...
                          all(cellfun('isclass', object, 'int64')) || all(cellfun('isclass', object, 'uint64')))
        nd = cellfun('ndims', object);
        same = all(nd == nd(1));
        for k = 1:nd(1) * same
            same = same && all(cellfun('size', object, k) == size(object{1}, k));
        end
        if same
            try
                oldobj = object;
                if iscell(object) && length(object) > 1 && ndims(object{1}) >= 2
                    catdim = size(object{1});
                    catdim = ndims(object{1}) - (catdim(end) == 1) + 1;
                    object = cat(catdim, object{:});
                    object = permute(object, ndims(object):-1:1);
                else
                    object = cell2mat(object.')';
                end
                if iscell(oldobj) && isstruct(object) && numel(object) > 1 && opt.simplifycellarray == 0
                    object = oldobj;
                end
            catch
            end
        end
    end
end

%% -------------------------------------------------------------------------

function r = lastidx_(c)
% the last index up to each position where c holds, 0 before the first (cummax(c .* (1:n)),
% which MATLAB has only since R2014b)
k = find(c);
r = cumsum(c);
r(r > 0) = k(r(r > 0));

%% -------------------------------------------------------------------------

function ctx = oldparser_(inputstr, opt)
% what the element-by-element parser needs to parse one array of the text
inputlen = length(inputstr);
ws = (inputstr == ' ' | inputstr == char(9) | inputstr == char(10) | inputstr == char(13));
k = [find(~ws), inputlen + 1];
opt.next_nonws_ = k(cumsum([true, ~ws(1:end - 1)]));   % the first non-blank at or after each
opt.next_nonws_ = opt.next_nonws_(1:inputlen);
opt.inputlen_ = inputlen;
opt.utf8bytes_ = exist('OCTAVE_VERSION', 'builtin') ~= 0;
opt.arraytokenidx_ = find(inputstr == '[' | inputstr == ']');
opt.arraytoken_ = inputstr(opt.arraytokenidx_);
opt.arraydepth_ = 1;
ctx.opt = opt;
ctx.esc = find(inputstr == '"' | inputstr == '\');
