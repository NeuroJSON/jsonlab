function [newdata, opt] = jdatadecode(data, varargin)
%
% newdata=jdatadecode(data,opt,...)
%
% Convert all JData object (in the form of a struct array) into an array
% (accepts JData objects loaded from either loadjson/loadubjson or
% jsondecode for MATLAB R2016b or later)
%
% This function implements the JData Specification Draft 3 (Jun. 2020) and
% select keywords from Draft 4 (Apr. 2026): _ArrayShape_ types range/identity/zero/
% circulant/hankel, _ArrayFillValue_, _ArrayCoords_, _ArrayUnits_, _TableIndex_,
% _TableSortOrder_, _DataSchema_, _EnumKey_/_EnumValue_/_EnumOrdered_,
% _ArrayChunks_, and ArrayType aliases float16/32/64 and byte.
% see http://github.com/NeuroJSON/jdata for details
%
% authors:Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      data: a struct array. If data contains JData keywords in the first
%            level children, these fields are parsed and regrouped into a
%            data object (arrays, trees, graphs etc) based on JData
%            specification. The JData keywords are
%               "_ArrayType_", "_ArraySize_", "_ArrayData_"
%               "_ArrayIsSparse_", "_ArrayIsComplex_",
%               "_ArrayZipType_", "_ArrayZipSize", "_ArrayZipData_"
%      opt: (optional) a list of 'Param',value pairs for additional options
%           The supported options include
%               Recursive: [1|0] if set to 1, will apply the conversion to
%                            every child; 0 to disable
%               Base64: [0|1] kept for compatibility: a _ArrayZipData_
%                         stored as text (JSON) is always taken as Base64
%                         and decoded first, bytes (BJData) never are
%               Prefix: ['x0x5F'|'x'] for JData files loaded via loadjson/loadubjson, the
%                         default JData keyword prefix is 'x0x5F'; if the
%                         json file is loaded using matlab2018's
%                         jsondecode(), the prefix is 'x'; this function
%                         attempts to automatically determine the prefix;
%                         for octave, the default value is an empty string ''.
%               FullArrayShape: [0|1] if set to 1, converting _ArrayShape_
%                         objects to full matrices, otherwise, stay sparse
%               MaxLinkLevel: [0|int] When expanding _DataLink_ pointers,
%                         this sets the maximum level of recursion
%               FormatVersion: [2|float]: set the JSONLab output version;
%                         since v2.0, JSONLab uses JData specification Draft 1
%                         for output format, it is incompatible with all
%                         previous releases; if old output is desired,
%                         please set FormatVersion to 1
%
% output:
%      newdata: the converted data if the input data does contain a JData
%               structure; otherwise, the same as the input.
%
% examples:
%      obj={[],{'test'},true,struct('sparse',sparse(2,3),'magic',uint8(magic(5)))}
%      jdata=jdatadecode(jdataencode(obj))
%      isequaln(obj,jdata)
%
% license:
%     BSD or GPL version 3, see LICENSE_{BSD,GPLv3}.txt files for details
%
% -- this function is part of JSONLab toolbox (http://neurojson.org/jsonlab)
%

newdata = data;
if (nargin == 2 && isstruct(varargin{1}))
    opt = varargin{1};
elseif (nargin > 2)
    opt = varargin2struct(varargin{:});
else
    opt = struct;
end

% Cache options to avoid repeated jsonopt calls
if ~isfield(opt, 'fullarrayshape_')
    opt.fullarrayshape_ = jsonopt('FullArrayShape', 0, opt);
    opt.maxlinklevel_ = jsonopt('MaxLinkLevel', 0, opt);
    opt.needbase64_ = jsonopt('Base64', 0, opt);
    opt.format_ = jsonopt('FormatVersion', 2, opt);
    opt.recursive_ = jsonopt('Recursive', 1, opt);

    % Determine prefix once and cache prefixed field names
    persistent isaliasaliased
    if isempty(isaliasaliased)
        isaliasaliased = isoctavemesh;
    end
    if isaliasaliased
        prefix = jsonopt('Prefix', '', opt);
    else
        prefix = jsonopt('Prefix', 'x0x5F', opt);
    end

    % Auto-detect prefix from struct field names when the user has not explicitly
    % specified one.  This handles cross-platform structs, e.g. a struct built with
    % x0x5F_-prefixed names in MATLAB and then decoded by Octave's jdatadecode
    % (or the reverse direction).
    if ~isfield(opt, 'Prefix') && ~isfield(opt, 'prefix') && isstruct(data) && numel(data) >= 1
        fnames = fieldnames(data(1));
        if ~isempty(fnames)
            has_x0x5F = any(cellfun(@(f) numel(f) > 6 && strncmp(f, 'x0x5F_', 6) && f(end) == '_', fnames));
            has_empty  = any(cellfun(@(f) numel(f) > 2  && f(1) == '_'           && f(end) == '_', fnames));
            if has_x0x5F
                prefix = 'x0x5F';
            elseif has_empty
                prefix = '';
            end
        end
    end
    opt.prefix_ = prefix;

    % Pre-compute all prefixed field names
    opt.N_ArrayType_ = [prefix '_ArrayType_'];
    opt.N_ArraySize_ = [prefix '_ArraySize_'];
    opt.N_ArrayData_ = [prefix '_ArrayData_'];
    opt.N_ArrayZipSize_ = [prefix '_ArrayZipSize_'];
    opt.N_ArrayZipData_ = [prefix '_ArrayZipData_'];
    opt.N_ArrayZipType_ = [prefix '_ArrayZipType_'];
    opt.N_ArrayIsComplex_ = [prefix '_ArrayIsComplex_'];
    opt.N_ArrayIsSparse_ = [prefix '_ArrayIsSparse_'];
    opt.N_ArrayShape_ = [prefix '_ArrayShape_'];
    opt.N_ArrayOrder_ = [prefix '_ArrayOrder_'];
    opt.N_ArrayLabel_ = [prefix '_ArrayLabel_'];
    opt.N_TableRecords_ = [prefix '_TableRecords_'];
    opt.N_TableRows_ = [prefix '_TableRows_'];
    opt.N_TableCols_ = [prefix '_TableCols_'];
    opt.N_TableData_ = [prefix '_TableData_'];
    opt.N_MapData_ = [prefix '_MapData_'];
    opt.N_GraphNodes_ = [prefix '_GraphNodes_'];
    opt.N_GraphEdges_ = [prefix '_GraphEdges_'];
    opt.N_GraphEdges0_ = [prefix '_GraphEdges0_'];
    opt.N_GraphMatrix_ = [prefix '_GraphMatrix_'];
    opt.N_ByteStream_ = [prefix '_ByteStream_'];
    opt.N_DataInfo_ = [prefix '_DataInfo_'];
    opt.N_DataLink_ = [prefix '_DataLink_'];
    opt.N_ArrayCoords_ = [prefix '_ArrayCoords_'];
    opt.N_ArrayUnits_ = [prefix '_ArrayUnits_'];
    opt.N_ArrayFillValue_ = [prefix '_ArrayFillValue_'];
    opt.N_ArrayChunks_ = [prefix '_ArrayChunks_'];
    opt.N_ArrayShuffle_ = [prefix '_ArrayShuffle_'];
    opt.N_ArrayZipEndian_ = [prefix '_ArrayZipEndian_'];
    opt.N_TableIndex_ = [prefix '_TableIndex_'];
    opt.N_TableSortOrder_ = [prefix '_TableSortOrder_'];
    opt.N_DataSchema_ = [prefix '_DataSchema_'];
    opt.N_EnumKey_ = [prefix '_EnumKey_'];
    opt.N_EnumValue_ = [prefix '_EnumValue_'];
    opt.N_EnumOrdered_ = [prefix '_EnumOrdered_'];
end

%% process non-structure inputs
if (~isstruct(data))
    if (iscell(data))
        newdata = cellfun(@(x) jdatadecode(x, opt), data, 'UniformOutput', false);
    elseif (isa(data, 'containers.Map'))
        newdata = containers.Map('KeyType', data.KeyType, 'ValueType', 'any');
        names = data.keys;
        for i = 1:length(names)
            newdata(names{i}) = jdatadecode(data(names{i}), opt);
        end
    end
    return
end

%% assume the input is a struct below
fn = fieldnames(data);
len = length(data);
prefix = opt.prefix_;
format = opt.format_;

% Check for alternate prefix
if (~isfield(data, opt.N_ArrayType_) && isfield(data, 'x_ArrayType_'))
    prefix = 'x';
    opt.prefix_ = 'x';
    % Update cached field names
    opt.N_ArrayType_ = 'x_ArrayType_';
    opt.N_ArraySize_ = 'x_ArraySize_';
    opt.N_ArrayData_ = 'x_ArrayData_';
    opt.N_ArrayZipSize_ = 'x_ArrayZipSize_';
    opt.N_ArrayZipData_ = 'x_ArrayZipData_';
    opt.N_ArrayZipType_ = 'x_ArrayZipType_';
    opt.N_ArrayIsComplex_ = 'x_ArrayIsComplex_';
    opt.N_ArrayIsSparse_ = 'x_ArrayIsSparse_';
    opt.N_ArrayShape_ = 'x_ArrayShape_';
    opt.N_ArrayOrder_ = 'x_ArrayOrder_';
    opt.N_ArrayLabel_ = 'x_ArrayLabel_';
    opt.N_ArrayCoords_ = 'x_ArrayCoords_';
    opt.N_ArrayUnits_ = 'x_ArrayUnits_';
    opt.N_ArrayFillValue_ = 'x_ArrayFillValue_';
    opt.N_ArrayChunks_ = 'x_ArrayChunks_';
    opt.N_ArrayShuffle_ = 'x_ArrayShuffle_';
    opt.N_ArrayZipEndian_ = 'x_ArrayZipEndian_';
    opt.N_TableIndex_ = 'x_TableIndex_';
    opt.N_TableData_ = 'x_TableData_';
    opt.N_TableSortOrder_ = 'x_TableSortOrder_';
    opt.N_DataSchema_ = 'x_DataSchema_';
    opt.N_EnumKey_ = 'x_EnumKey_';
    opt.N_EnumValue_ = 'x_EnumValue_';
    opt.N_EnumOrdered_ = 'x_EnumOrdered_';
end

%% recursively process subfields
if (opt.recursive_ == 1)
    for i = 1:length(fn) % depth-first
        for j = 1:len
            if (isstruct(data(j).(fn{i})) || isa(data(j).(fn{i}), 'containers.Map'))
                newdata(j).(fn{i}) = jdatadecode(data(j).(fn{i}), opt);
            elseif (iscell(data(j).(fn{i})))
                newdata(j).(fn{i}) = cellfun(@(x) jdatadecode(x, opt), newdata(j).(fn{i}), 'UniformOutput', false);
            end
        end
    end
end

% Use cached field names
N_ArrayType = opt.N_ArrayType_;
N_ArrayData = opt.N_ArrayData_;
N_ArrayZipData = opt.N_ArrayZipData_;
N_ArrayZipSize = opt.N_ArrayZipSize_;
N_ArrayZipType = opt.N_ArrayZipType_;
N_ArraySize = opt.N_ArraySize_;
N_ArrayIsComplex = opt.N_ArrayIsComplex_;
N_ArrayIsSparse = opt.N_ArrayIsSparse_;
N_ArrayShape = opt.N_ArrayShape_;
N_ArrayOrder = opt.N_ArrayOrder_;
N_ArrayLabel = opt.N_ArrayLabel_;
N_ArrayFillValue = opt.N_ArrayFillValue_;
N_ArrayCoords = opt.N_ArrayCoords_;
N_ArrayUnits = opt.N_ArrayUnits_;
N_ArrayChunks = opt.N_ArrayChunks_;
N_ArrayShuffle = opt.N_ArrayShuffle_;
N_ArrayZipEndian = opt.N_ArrayZipEndian_;
N_TableIndex = opt.N_TableIndex_;
N_TableSortOrder = opt.N_TableSortOrder_;

%% an array whose payload is kept in a file beside the document
%
% A large dataset writes the header here and a _DataLink_ where the bytes
% would be, so the test below -- which wants a payload that is not a struct
% -- passes such an array over, and the link inside it was then resolved on
% its own: the bytes arrived in the payload field with nothing left to
% inflate them, and the array stayed a struct of its own header.  Fetched
% here instead, before that test, so that an array kept in a file decodes
% exactly as one kept in the document does.  Only with MaxLinkLevel, which
% is what says a fetch is wanted at all.
if (opt.maxlinklevel_ > 0 && isfield(data, N_ArrayType))
    linked = cell(len, 1);
    gotlink = false;
    for j = 1:len
        for payload = {N_ArrayZipData, N_ArrayData}
            pname = payload{1};
            if (isfield(data, pname) && isstruct(data(j).(pname)) && ...
                isfield(data(j).(pname), opt.N_DataLink_))
                if (opt.recursive_ == 1 && ~isstruct(newdata(j).(pname)))
                    % the walk over the subfields above has already fetched
                    % it; asking again would be a second read of the file
                    linked{j} = newdata(j).(pname);
                else
                    linked{j} = jdatadecode(data(j).(pname), opt);
                end
                gotlink = gotlink || ~isstruct(linked{j});
            end
        end
    end
    if (gotlink)
        % The file holds the array, not the bytes of it, so this header has
        % nothing left to unpack: the linked value is the array.  Assigned
        % here and left to fall through -- the test below wants a payload
        % that is not a struct and so passes this array over, which is what
        % used to leave the fetched bytes sitting in the payload field with
        % nothing to inflate them.
        newdata = linked;
        if (len == 1)
            newdata = newdata{1};
        end
    end
end

%% handle array data
% (a "zero" _ArrayShape_ may leave out _ArrayData_: its _ArraySize_ is all it needs)
iszero = isfield(data, N_ArrayType) && isfield(data, N_ArrayShape) && ~isfield(data, N_ArrayData) && ...
    ~isfield(data, N_ArrayZipData) && all(arrayfun(@(d) strcmpi(shapename_(d.(N_ArrayShape)), 'zero'), data));
if (iszero)
    [data.(N_ArrayData)] = deal([]);
end
if (isfield(data, N_ArrayType) && (isfield(data, N_ArrayData) || (isfield(data, N_ArrayZipData) && ~isstruct(data.(N_ArrayZipData)))))
    newdata = cell(len, 1);
    for j = 1:len
        if (isfield(data, N_ArrayZipSize) && isfield(data, N_ArrayZipData))
            zipmethod = 'zip';
            if (isstruct(data(j).(N_ArrayZipSize)))
                data(j).(N_ArrayZipSize) = jdatadecode(data(j).(N_ArrayZipSize), opt);
            end
            dims = data(j).(N_ArrayZipSize)(:)';
            if (iscell(dims))
                dims = cell2mat(dims);     % (a list read as a cell, as SimplifyCell 0 gives)
            end
            if (length(dims) == 1)
                dims = [1 dims];
            end
            if (isfield(data, N_ArrayZipType))
                zipmethod = data(j).(N_ArrayZipType);
            end
            % several codecs (a list): decoded from the first (left-most) to the last
            knownzip = {'zlib', 'gzip', 'lzma', 'lzip', 'lz4', 'lz4hc', 'zstd', 'base64', 'identity', 'labelac', 'slabelac'};
            if (ischar(zipmethod))
                % one codec (the common case): no list to build
                zipmethod = lower(zipmethod);
                zipmethods = {zipmethod};
                if (~(ismember(zipmethod, knownzip) || strncmp(zipmethod, 'blosc2', 6)))
                    zipmethod = 'unknown';
                end
            else
                zipmethods = cellfun(@(m) lower(char(m)), reshape(cellstr(zipmethod), 1, []), 'UniformOutput', false);
                zipmethod = 'unknown';
                if (~isempty(zipmethods) && all(ismember(zipmethods, knownzip) | strncmp(zipmethods, 'blosc2', 6)))
                    zipmethod = zipmethods{1};  % (the last applied: whether JSON added its Base64)
                end
            end
            if (~strcmp(zipmethod, 'unknown'))
                decodeparam = {};
                if (numel(zipmethods) > 1)
                    decompfun = @(blob, varargin) zipdecchain_(blob, zipmethods);
                elseif (~isempty(regexp(zipmethod, '^blosc2', 'once')))
                    decompfun = @blosc2decode;
                    decodeparam = {zipmethod};
                else
                    decompfun = str2func([zipmethod 'decode']);
                end
                arraytype = char(data(j).(N_ArrayType));
                switch arraytype  % normalize float16/32/64 aliases (JData spec)
                    case 'float16'
                        arraytype = 'half';
                    case 'float32'
                        arraytype = 'single';
                    case 'float64'
                        arraytype = 'double';
                    case 'byte'
                        arraytype = 'uint8';  % the byte alias: 8-bit bytes, read as uint8
                end
                % _ArrayShuffle_: the bytes of each payload (each chunk) were
                % regrouped by byte position before compressing; put back
                % after inflating, before the bytes become numbers
                nshuffle = 0;
                if (isfield(data, N_ArrayShuffle) && ~isempty(data(j).(N_ArrayShuffle)))
                    nshuffle = double(data(j).(N_ArrayShuffle)(1));
                    if (nshuffle < 0)
                        error('bit-wise shuffled payloads (_ArrayShuffle_ < 0) are not supported');
                    end
                end
                if (nshuffle > 1)
                    inflate = decompfun;
                    decompfun = @(blob, varargin) unshuffle_(inflate(blob, varargin{:}), nshuffle);
                end
                chartype = 0;
                if (strcmp(arraytype, 'logical') && isfield(data, N_ArrayIsSparse) && flag_(data(j).(N_ArrayIsSparse)))
                    arraytype = 'double';  % (a sparse logical's [index; value] pairs are written as doubles)
                end
                if (strcmp(arraytype, 'char') || strcmp(arraytype, 'logical'))
                    chartype = 1 + strcmp(arraytype, 'logical');   % 1: char, 2: logical
                    arraytype = 'uint8';
                end
                swapend = isfield(data, N_ArrayZipEndian) && ~isempty(data(j).(N_ArrayZipEndian)) && ...
                    strcmpi(char(data(j).(N_ArrayZipEndian)), 'big') ~= bigendian_();
                zipdata = data(j).(N_ArrayZipData);
                % Base64: a payload stored as text (JSON) is the Base64 of its bytes, bytes
                % (BJData) are raw, whatever the Base64 option says (a first "base64" codec's
                % text is stored as it is); chunk tiles are told apart one by one
                unb64 = ~strcmp(zipmethod, 'base64') && (ischar(zipdata) || isa(zipdata, 'string'));
                unb64tile = ~strcmp(zipmethod, 'base64');
                if (isfield(data, N_ArrayChunks) && isa(zipdata, 'uint8') && size(zipdata, 1) > 1 && size(zipdata, 2) > 1)
                    % compressed tiles of one length, read back as a matrix (a row each); a
                    % single payload is a vector
                    zipdata = num2cell(zipdata, 2)';
                end
                if (isfield(data, N_ArrayChunks) && (iscell(zipdata) || ((isnumeric(zipdata) || islogical(zipdata)) && ~isa(zipdata, 'uint8'))))
                    % (a list of raw or constant tiles alone may have been read as a numeric array)
                    chunks_cell = zipdata;
                    chunkshape = double(data(j).(N_ArrayChunks));
                    % a tile stored as null, a constant or its raw numbers (chunk extension 4.3)
                    fillval = [];
                    if (isfield(data, N_ArrayFillValue) && ~isempty(data(j).(N_ArrayFillValue)))
                        fillval = data(j).(N_ArrayFillValue);
                    end
                    tilefun = @(elem, n, nre) chunktile_(elem, n, nre, arraytype, decompfun, decodeparam, ...
                                                         unb64tile, fillval, swapend);
                    if (numel(chunkshape) == 1)
                        % 1-D chunked decode: concatenate flat byte buffers
                        nchunks = ceil(prod(double(dims)) / chunkshape);
                        chunks_cell = chunklist_(chunks_cell, nchunks);
                        % Collect the chunks, then concatenate once. Growing a
                        % buffer inside the loop recopies every byte decoded so
                        % far on each iteration, making the assembly quadratic
                        % in the chunk count. The leading empty element keeps
                        % the concatenation uint8 when nchunks is 0.
                        chunkparts = cell(1, nchunks + 1);
                        chunkparts{1} = zeros(1, 0, arraytype);
                        total = prod(double(dims));
                        nreal = total;          % (a dense complex buffer: the real parts, then the imaginary)
                        if (isfield(data, N_ArrayIsComplex) && flag_(data(j).(N_ArrayIsComplex)) && ...
                            ~isfield(data, N_ArrayShape) && ~(isfield(data, N_ArrayIsSparse) && flag_(data(j).(N_ArrayIsSparse))))
                            nreal = total / 2;
                        end
                        for ci = 1:nchunks
                            p0 = (ci - 1) * chunkshape;
                            n = max(0, min(chunkshape, total - p0));
                            tmpchunk = tilefun(chunks_cell{ci}, n, max(0, min(n, nreal - p0)));
                            chunkparts{ci + 1} = tmpchunk(:)';
                        end
                        ndata = [chunkparts{:}];
                    else
                        % N-D chunked decode: two modes depending on array type.
                        % Dense: _ArrayChunks_ is in _ArraySize_ (original) order;
                        %   tiles the row-major permuted intermediate.
                        % Non-dense (sparse/shaped): _ArrayChunks_ is in _ArrayZipSize_ order;
                        %   tiles the logical processed array.
                        isdense_chunk = ~(isfield(data, N_ArrayIsSparse) && flag_(data(j).(N_ArrayIsSparse))) && ~isfield(data, N_ArrayShape);
                        if (isdense_chunk)
                            origsize = double(data(j).(N_ArraySize)(:)');  % e.g. [3,4,5]
                            ndim = numel(origsize);
                            chunkshape_perm = fliplr(chunkshape);          % permuted-space chunk
                            arrsize_perm = fliplr(origsize);               % e.g. [5,4,3]
                            % _ArrayOrder_ "c": the grid and each tile are column-major
                            % (chunk extension 3.3), MATLAB's own order, so nothing is
                            % flipped and the buffer below is the column-major one
                            if (isfield(data, N_ArrayOrder) && ~isempty(data(j).(N_ArrayOrder)) && ...
                                any(data(j).(N_ArrayOrder)(1) == 'cC'))
                                chunkshape_perm = chunkshape;
                                arrsize_perm = origsize;
                            end
                            chunkshape_perm(end + 1:ndim) = arrsize_perm(numel(chunkshape_perm) + 1:end);
                            chunkshape_perm = min(chunkshape_perm, arrsize_perm);
                            nchunks_nd = ceil(arrsize_perm ./ chunkshape_perm);
                            ntiles = prod(nchunks_nd);
                            chunks_cell = chunklist_(chunks_cell, ntiles);
                            iscpx_arr = isfield(data, N_ArrayIsComplex) && flag_(data(j).(N_ArrayIsComplex));
                            if (iscpx_arr)
                                ndata = complex(cast(zeros(arrsize_perm), arraytype));
                            else
                                ndata = cast(zeros(arrsize_perm), arraytype);
                            end
                            tidx = cell(1, ndim);
                            for ci = 1:ntiles
                                [tidx{:}] = ind2sub(nchunks_nd, ci);
                                ranges = cell(1, ndim);
                                tilesize = zeros(1, ndim);
                                for d = 1:ndim
                                    r1 = (tidx{d} - 1) * chunkshape_perm(d) + 1;
                                    r2 = min(tidx{d} * chunkshape_perm(d), arrsize_perm(d));
                                    ranges{d} = r1:r2;
                                    tilesize(d) = r2 - r1 + 1;
                                end
                                ntile = prod(tilesize);
                                rawchunk = tilefun(chunks_cell{ci}, ntile * (1 + iscpx_arr), ntile);
                                if (iscpx_arr)
                                    half = numel(rawchunk) / 2;
                                    ndata(ranges{:}) = complex(reshape(rawchunk(1:half), tilesize), ...
                                                               reshape(rawchunk(half + 1:end), tilesize));
                                else
                                    ndata(ranges{:}) = reshape(rawchunk, tilesize);
                                end
                            end
                            % Flatten assembled permuted array to row for downstream processing
                            if (iscpx_arr)
                                ndata = [real(ndata(:))', imag(ndata(:))'];
                                data(j).(N_ArrayZipSize) = [2, numel(ndata) / 2];
                            else
                                ndata = ndata(:).';
                                data(j).(N_ArrayZipSize) = [1, numel(ndata)];
                            end
                            dims = data(j).(N_ArrayZipSize);
                        else
                            % Non-dense: tile logical _ArrayZipSize_ shape; keep ZipSize unchanged.
                            zipsize = double(data(j).(N_ArrayZipSize)(:)');  % e.g. [3,K] sparse
                            ndim = numel(zipsize);
                            chunkshape_nd = chunkshape;
                            chunkshape_nd(end + 1:ndim) = zipsize(numel(chunkshape_nd) + 1:end);
                            chunkshape_nd = min(chunkshape_nd, zipsize);
                            nchunks_nd = ceil(zipsize ./ chunkshape_nd);
                            ntiles = prod(nchunks_nd);
                            chunks_cell = chunklist_(chunks_cell, ntiles);
                            ndata = cast(zeros(zipsize), arraytype);
                            tidx = cell(1, ndim);
                            for ci = 1:ntiles
                                [tidx{:}] = ind2sub(nchunks_nd, ci);
                                ranges = cell(1, ndim);
                                tilesize = zeros(1, ndim);
                                for d = 1:ndim
                                    r1 = (tidx{d} - 1) * chunkshape_nd(d) + 1;
                                    r2 = min(tidx{d} * chunkshape_nd(d), zipsize(d));
                                    ranges{d} = r1:r2;
                                    tilesize(d) = r2 - r1 + 1;
                                end
                                rawchunk = tilefun(chunks_cell{ci}, prod(tilesize), prod(tilesize));
                                ndata(ranges{:}) = reshape(rawchunk, tilesize);
                            end
                            % Re-flatten to "rows-concatenated" format for downstream ZipSize block
                            ndata = permute(ndata, ndim:-1:1);
                            ndata = ndata(:)';
                            % _ArrayZipSize_ stays unchanged; dims already set from line 236
                        end
                    end
                else
                    blob = data(j).(N_ArrayZipData);
                    if (unb64)
                        blob = base64decode(char(blob));
                    end
                    blob = decompfun(blob, decodeparam{:});
                    if (numel(zipmethods) == 1 && strcmp(zipmethod, 'base64') && ischar(data(j).(N_ArrayZipData)))
                        % "base64" in JSON: the codec's Base64 text stored as the string; one
                        % encoded once more (as JSON's text of binary data, by earlier jdai) too
                        blob = rebase64_(blob, prod(double(dims)), arraytype);
                    end
                    ndata = reshape(typecast(blob, arraytype), dims);
                end
                % _ArrayZipEndian_: the byte order of the numbers before compressing
                % (little when missing)
                if (swapend)
                    ndata = swapbytes(ndata);
                end
                if (chartype == 1)
                    ndata = double(ndata);  % the bytes: text once shaped (chartext_)
                elseif (chartype == 2)
                    ndata = logical(ndata);
                end
            else
                error('compression method is not supported');
            end
        else
            if (isstruct(data(j).(N_ArrayData)))
                data(j).(N_ArrayData) = jdatadecode(data(j).(N_ArrayData), opt);
            end
            if (isstruct(data(j).(N_ArrayData)) && isfield(data(j).(N_ArrayData), N_ArrayType))
                data(j).(N_ArrayData) = jdatadecode(data(j).(N_ArrayData), opt);
            end
            if (iscell(data(j).(N_ArrayData)))
                data(j).(N_ArrayData) = cell2mat(cellfun(@(x) double(x(:)), data(j).(N_ArrayData), 'uniformoutput', 0)).';
            end
            arrtype = char(data(j).(N_ArrayType));
            switch arrtype  % normalize float16/32/64 aliases (JData spec)
                case 'float16'
                    arrtype = 'half';
                case 'float32'
                    arrtype = 'single';
                case 'float64'
                    arrtype = 'double';
                case 'byte'
                    arrtype = 'uint8';  % the byte alias: 8-bit bytes, read as uint8
            end
            if (strcmp(arrtype, 'logical') && isfield(data, N_ArrayIsSparse) && flag_(data(j).(N_ArrayIsSparse)))
                ndata = double(data(j).(N_ArrayData));  % (the indices too: cast to logical, all were 1)
            elseif (strcmp(arrtype, 'char'))
                ndata = double(data(j).(N_ArrayData));  % the bytes: text once shaped (chartext_)
            else
                ndata = cast(data(j).(N_ArrayData), arrtype);
            end
        end
        if (isfield(data, N_ArrayZipSize))
            if (isstruct(data(j).(N_ArrayZipSize)))
                data(j).(N_ArrayZipSize) = jdatadecode(data(j).(N_ArrayZipSize), opt);
            end
            dims = data(j).(N_ArrayZipSize)(:)';
            if (iscell(dims))
                dims = cell2mat(dims);
            end
            if (length(dims) == 1)
                dims = [1 dims];
            end
            ndata = reshape(ndata(:), fliplr(dims));
            ndata = permute(ndata, ndims(ndata):-1:1);
        end
        iscpx = 0;
        if (isfield(data, N_ArrayIsComplex) && isstruct(data(j).(N_ArrayIsComplex)))
            data(j).(N_ArrayIsComplex) = jdatadecode(data(j).(N_ArrayIsComplex), opt);
        end
        if (isfield(data, N_ArrayIsComplex) && flag_(data(j).(N_ArrayIsComplex)))
            iscpx = 1;
        end
        iscol = 0;
        if (isfield(data, N_ArrayOrder))
            arrayorder = data(j).(N_ArrayOrder);
            if (~isempty(arrayorder) && (arrayorder(1) == 'c' || arrayorder(1) == 'C'))
                iscol = 1;
            end
        end
        if (isfield(data, N_ArrayIsSparse) && isstruct(data(j).(N_ArrayIsSparse)))
            data(j).(N_ArrayIsSparse) = jdatadecode(data(j).(N_ArrayIsSparse), opt);
        end
        if (isfield(data, N_ArrayIsSparse) && flag_(data(j).(N_ArrayIsSparse)))
            if (isfield(data, N_ArraySize))
                if (isstruct(data(j).(N_ArraySize)))
                    data(j).(N_ArraySize) = jdatadecode(data(j).(N_ArraySize), opt);
                end
                dim = data(j).(N_ArraySize)(:)';
                if (iscell(dim))
                    dim = cell2mat(dim);
                end
                dim = double(dim);
                if (length(dim) == 1)
                    dim = [1 dim];
                end
                if (iscpx)
                    ndata(end - 1, :) = complex(ndata(end - 1, :), ndata(end, :));
                end
                if isempty(ndata)
                    % All-zeros sparse
                    ndata = sparse(dim(1), prod(dim(2:end)));
                elseif dim(1) == 1
                    % Sparse row vector
                    ndata = sparse(1, ndata(1, :), ndata(2, :), dim(1), prod(dim(2:end)));
                elseif dim(2) == 1
                    % Sparse column vector
                    ndata = sparse(ndata(1, :), 1, ndata(2, :), dim(1), prod(dim(2:end)));
                else
                    % Generic sparse array.
                    ndata = sparse(ndata(1, :), ndata(2, :), ndata(3, :), dim(1), prod(dim(2:end)));
                end
            else
                if (iscpx && size(ndata, 2) == 4)
                    ndata(3, :) = complex(ndata(3, :), ndata(4, :));
                end
                ndata = sparse(ndata(1, :), ndata(2, :), ndata(3, :));
            end
            if (strcmp(char(data(j).(N_ArrayType)), 'logical'))
                ndata = logical(ndata);  % (built from numbers: see the cast above)
            end
        elseif (isfield(data, N_ArrayShape))
            if (isstruct(data(j).(N_ArrayShape)))
                data(j).(N_ArrayShape) = jdatadecode(data(j).(N_ArrayShape), opt);
            end
            if (iscpx)
                if (size(ndata, 1) == 2)
                    dim = size(ndata);
                    dim(end + 1) = 1;
                    arraydata = reshape(complex(ndata(1, :), ndata(2, :)), dim(2:end));
                else
                    error('The first dimension must be 2 for complex-valued arrays');
                end
            else
                arraydata = data(j).(N_ArrayData);
            end
            shapeid = data(j).(N_ArrayShape);
            if (isfield(data, N_ArrayZipSize))
                datasize = data.(N_ArrayZipSize);
                if (iscell(datasize))
                    datasize = cell2mat(datasize);
                end
                datasize = double(datasize);
                if (iscpx)
                    datasize = datasize(2:end);
                end
            else
                datasize = size(arraydata);
            end
            if (isstruct(data(j).(N_ArraySize)))
                data(j).(N_ArraySize) = jdatadecode(data(j).(N_ArraySize), opt);
            end
            arraysize = data.(N_ArraySize);

            if (iscell(arraysize))
                arraysize = cell2mat(arraysize);
            end
            arraysize = double(arraysize);
            if (ischar(shapeid))
                shapeid = {shapeid};
            end
            arraydata = double(arraydata).';
            if (iscpx && isreal(arraydata))  % [real; imag] rows (or row-major, flattened): complex values
                cols = arraydata;
                if (isvector(cols) && mod(numel(cols), 2) == 0)
                    cols = reshape(cols(:), [], 2);
                end
                if (size(cols, 2) == 2)
                    arraydata = complex(cols(:, 1), cols(:, 2));
                end
            end
            arraytypestr = char(data(j).(N_ArrayType));
            switch arraytypestr  % normalize float16/32/64 aliases (JData spec)
                case 'float16'
                    arraytypestr = 'half';
                case 'float32'
                    arraytypestr = 'single';
                case 'float64'
                    arraytypestr = 'double';
                case 'byte'
                    arraytypestr = 'uint8';  % the byte alias: 8-bit bytes, read as uint8
            end
            if (strcmpi(shapeid{1}, 'diag'))
                ndata = spdiags(arraydata(:), 0, arraysize(1), arraysize(2));
            elseif (any(strcmpi(shapeid{1}, {'upper', 'uppersymm', 'upperherm'})))
                % (the row-major upper triangle of an m x n matrix: the column-major lower
                % triangle of its n x m transpose; also for a non-square matrix)
                ndata = zeros(fliplr(double(arraysize(:)')));
                ndata(tril(true(size(ndata)))) = arraydata(:);
                ndata = ndata.';
                if (strcmpi(shapeid{1}, 'uppersymm'))
                    ndata = ndata + triu(ndata, 1).';   % (the lower triangle mirrors the upper)
                elseif (strcmpi(shapeid{1}, 'upperherm'))
                    ndata = ndata + triu(ndata, 1)';    % (conjugated: Hermitian)
                end
            elseif (any(strcmpi(shapeid{1}, {'lower', 'lowersymm', 'lowerherm'})))
                ndata = zeros(fliplr(double(arraysize(:)')));
                ndata(triu(true(size(ndata)))) = arraydata(:);
                ndata = ndata.';
                if (strcmpi(shapeid{1}, 'lowersymm'))
                    ndata = ndata + tril(ndata, -1).';  % (the upper triangle mirrors the lower)
                elseif (strcmpi(shapeid{1}, 'lowerherm'))
                    ndata = ndata + tril(ndata, -1)';   % (conjugated: Hermitian)
                end
            elseif (any(strcmpi(shapeid{1}, {'upperband', 'uppersymmband', 'upperhermband'})))
                if (length(shapeid) > 1 && isvector(arraydata))
                    datasize = double([shapeid{2} + 1, prod(datasize) / (shapeid{2} + 1)]);
                end
                ndata = bandmatrix_(arraydata, datasize(1), arraysize, datasize(1) - 1:-1:0);
                if (strcmpi(shapeid{1}, 'uppersymmband'))
                    diagonal = diag(ndata);
                    ndata = ndata + ndata.';
                    ndata(1:arraysize(1) + 1:end) = diagonal;
                elseif (strcmpi(shapeid{1}, 'upperhermband'))  % (conjugated: Hermitian)
                    diagonal = diag(ndata);
                    ndata = ndata + ndata';
                    ndata(1:arraysize(1) + 1:end) = diagonal;
                end
            elseif (any(strcmpi(shapeid{1}, {'lowerband', 'lowersymmband', 'lowerhermband'})))
                if (length(shapeid) > 1 && isvector(arraydata))
                    datasize = double([shapeid{2} + 1, prod(datasize) / (shapeid{2} + 1)]);
                end
                ndata = bandmatrix_(arraydata, datasize(1), arraysize, 0:-1:-(datasize(1) - 1));
                if (strcmpi(shapeid{1}, 'lowersymmband'))
                    diagonal = diag(ndata);
                    ndata = ndata + ndata.';
                    ndata(1:arraysize(1) + 1:end) = diagonal;
                elseif (strcmpi(shapeid{1}, 'lowerhermband'))  % (conjugated: Hermitian)
                    diagonal = diag(ndata);
                    ndata = ndata + ndata';
                    ndata(1:arraysize(1) + 1:end) = diagonal;
                end
            elseif (strcmpi(shapeid{1}, 'band'))
                if (length(shapeid) > 1 && isvector(arraydata))
                    datasize = double([shapeid{2} + shapeid{3} + 1, prod(datasize) / (shapeid{2} + shapeid{3} + 1)]);
                end
                ndata = bandmatrix_(arraydata, datasize(1), arraysize, double(shapeid{2}):-1:-double(shapeid{3}));
            elseif (strcmpi(shapeid{1}, 'toeplitz'))
                arraydata = reshape(arraydata, flipud(datasize(:))');
                ndata = toeplitz(arraydata(1:arraysize(1), 2), arraydata(1:arraysize(2), 1));
            elseif (strcmpi(shapeid{1}, 'identity'))
                ndata = cast(double(arraydata(1)) * eye(arraysize(1)), arraytypestr);
            elseif (strcmpi(shapeid{1}, 'zero'))
                ndata = cast(zeros(arraysize), arraytypestr);
            elseif (strcmpi(shapeid{1}, 'circulant'))
                c = arraydata(:);
                n = length(c);
                if (n > 1)
                    colidx = [1; (n:-1:2)'];  % first-column index: [1, n, n-1, ..., 2]
                    ndata = cast(toeplitz(c(colidx), c.'), arraytypestr);
                else
                    ndata = cast(c(1), arraytypestr);
                end
            elseif (strcmpi(shapeid{1}, 'hankel'))
                m = arraysize(1);
                n = arraysize(2);
                first_row = arraydata(1:n, 1).';
                last_col  = arraydata(1:m, 2).';
                h = [first_row, last_col(2:end)];
                hc = h(1:m);
                hr = h(m:m + n - 1);
                ndata = cast(hankel(hc, hr), arraytypestr);
            elseif (strcmpi(shapeid{1}, 'range'))
                if (size(arraydata, 2) == 1)
                    % 1-D range: _ArrayData_ = [start; end] (2x1 after .'); a one-element
                    % _ArraySize_ ([N], as the specification's example has it) is a row
                    if (numel(arraysize) == 1)
                        arraysize = [1 arraysize];
                    end
                    ndata = cast(reshape(linspace(double(arraydata(1)), double(arraydata(2)), prod(arraysize)), arraysize), arraytypestr);
                else
                    % N-D separable grid: _ArrayData_ is 2 x ndim after .'
                    ndim = length(arraysize);
                    axes = cell(1, ndim);
                    for idim = 1:ndim
                        axes{idim} = cast(linspace(double(arraydata(1, idim)), double(arraydata(2, idim)), arraysize(idim)), arraytypestr);
                    end
                    ndata = axes;
                end
            end
            if (opt.fullarrayshape_ && issparse(ndata))
                ndata = cast(full(ndata), arraytypestr);
            end
        elseif (isfield(data, N_ArraySize))
            if (isstruct(data(j).(N_ArraySize)))
                data(j).(N_ArraySize) = jdatadecode(data(j).(N_ArraySize), opt);
            end
            if (iscpx)
                % one complex element: [real; imag], also when a reader simplified its two
                % one-element rows to a row (loadyaml, as saveyaml writes 1+2i)
                if (size(ndata, 1) == 1 && numel(ndata) == 2)
                    ndata = ndata.';
                end
                ndata = complex(ndata(1, :), ndata(2, :));
            end
            % a one-element _ArraySize_ (a 1-D array, as jdai and numpy write it) is a row, as a
            % 1-D typed array read by loadbj is: [N] taken as [1 N] before the row-major flip,
            % which would otherwise make it a column
            if (iscell(data(j).(N_ArraySize)))
                data(j).(N_ArraySize) = cell2mat(data(j).(N_ArraySize));
            end
            if (numel(data(j).(N_ArraySize)) == 1)
                data(j).(N_ArraySize) = [1 data(j).(N_ArraySize)];
            end
            if (format > 1.9 && iscol == 0)
                data(j).(N_ArraySize) = data(j).(N_ArraySize)(end:-1:1);
            end
            dims = data(j).(N_ArraySize)(:)';
            if (iscell(dims))
                dims = cell2mat(dims);
            end
            if (length(dims) == 1)
                dims = [1 dims];
            end
            ndata = reshape(ndata(:), dims(:)');
            if (format > 1.9 && iscol == 0)
                % over all of _ArraySize_: reshape drops trailing singletons, which would lose
                % a leading 1 of the stored size ([1,3,2] would come out 3x2)
                ndata = permute(ndata, max(numel(dims), ndims(ndata)):-1:1);
            end
        end
        if (isfield(data, N_ArrayFillValue) && ~isempty(data(j).(N_ArrayFillValue)) && isnumeric(ndata))
            fillval = double(data(j).(N_ArrayFillValue));
            if (isfloat(ndata))
                ndata(ndata == fillval) = NaN;
            end
        end
        if (isnumeric(ndata) && ~issparse(ndata) && isfield(data, N_ArrayType) && strcmp(char(data(j).(N_ArrayType)), 'char'))
            ndata = chartext_(ndata);
        end
        newdata{j} = ndata;
    end
    if (len == 1)
        newdata = newdata{1};
    end
    if (isfield(data, N_ArrayLabel))
        newdata = jdict(newdata);
        newdata.setattr('dims', data(j).(N_ArrayLabel));
    end
    if (isfield(data, N_ArrayCoords) || isfield(data, N_ArrayUnits))
        if (~isa(newdata, 'jdict'))
            newdata = jdict(newdata);
        end
        if (isfield(data, N_ArrayCoords))
            newdata.setattr('coords', data(j).(N_ArrayCoords));
        end
        if (isfield(data, N_ArrayUnits))
            newdata.setattr('units', data(j).(N_ArrayUnits));
        end
    end
end

%% handle table data
N_TableRecords = opt.N_TableRecords_;
% (Octave has no table: a table stays the struct it is stored as)
hastable = (exist('cell2table') ~= 0);
if (hastable && isfield(data, N_TableRecords))
    decoded = newdata;
    newdata = cell(len, 1);
    N_TableRows = opt.N_TableRows_;
    N_TableCols = opt.N_TableCols_;
    for j = 1:len
        ndata = data(j).(N_TableRecords);
        if (isstruct(decoded) && isfield(decoded, N_TableRecords) && ~isstruct(decoded(j).(N_TableRecords)))
            % the records as decoded above: an annotated (e.g. compressed) 2-D array
            ndata = decoded(j).(N_TableRecords);
        end
        if (iscell(ndata))
            if (any(cellfun('isclass', ndata, 'cell')))  % rows: a cell or (numbers only) an array each
                rownum = length(ndata);
                colnum = length(ndata{1});
                nd = cell(rownum, colnum);
                for i1 = 1:rownum
                    row = ndata{i1};
                    if (~iscell(row))
                        row = num2cell(row);  % (a row of numbers only: read back as an array)
                    end
                    for i2 = 1:colnum
                        nd{i1, i2} = row{i2};
                    end
                end
                newdata{j} = cell2table(nd);
            else
                newdata{j} = cell2table(ndata);
            end
        else
            newdata{j} = array2table(ndata);
        end
        if (isfield(data(j), N_TableRows) && ~isempty(data(j).(N_TableRows)))
            newdata{j}.Properties.RowNames = tablenames_(data(j).(N_TableRows));
        end
        if (isfield(data(j), N_TableCols) && ~isempty(data(j).(N_TableCols)))
            [names, types] = tablenames_(data(j).(N_TableCols));
            newdata{j}.Properties.VariableNames = names;
            for k = 1:min(numel(types), width(newdata{j}))
                newdata{j}.(k) = tablecast_(newdata{j}.(k), types{k});
            end
        end
        if (isfield(data(j), N_TableIndex) && ~isempty(data(j).(N_TableIndex)))
            if (isempty(newdata{j}.Properties.UserData))
                newdata{j}.Properties.UserData = struct;
            end
            newdata{j}.Properties.UserData.TableIndex = data(j).(N_TableIndex);
        end
        if (isfield(data(j), N_TableSortOrder) && ~isempty(data(j).(N_TableSortOrder)))
            if (isempty(newdata{j}.Properties.UserData))
                newdata{j}.Properties.UserData = struct;
            end
            newdata{j}.Properties.UserData.TableSortOrder = data(j).(N_TableSortOrder);
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% a table stored as a structure of arrays (columns) or an array of structures (rows)
N_TableData = opt.N_TableData_;
if (hastable && isfield(data, N_TableData))
    decoded = newdata;
    newdata = cell(len, 1);
    for j = 1:len
        if (isstruct(decoded) && isfield(decoded, N_TableData))
            cols = decoded(j).(N_TableData);
        else
            cols = jdatadecode(data(j).(N_TableData), opt);
        end
        try
            newdata{j} = jdatatable_(cols, data(j), opt);
        catch
            newdata{j} = decoded(j);
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% handle map data
N_MapData = opt.N_MapData_;
if (isfield(data, N_MapData))
    newdata = cell(len, 1);
    for j = 1:len
        [key, val] = mappairs_(data(j).(N_MapData));
        for k = 1:numel(val)
            val{k} = jdatadecode(val{k}, opt);
        end
        if (isempty(key))
            newdata{j} = containers.Map();
        elseif (all(cellfun(@(x) isnumeric(x) && isscalar(x), key)))
            newdata{j} = containers.Map(cellfun(@double, key, 'UniformOutput', false), val, 'UniformValues', false);
        elseif (all(cellfun(@ischar, key)))
            newdata{j} = containers.Map(key, val, 'UniformValues', false);
        else
            % keys of mixed types, which a containers.Map cannot hold: the {key, value} pairs, one per row
            newdata{j} = [key(:), val(:)];
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% handle enum data (_EnumKey_ / _EnumValue_ / _EnumOrdered_)
N_EnumKey = opt.N_EnumKey_;
N_EnumValue = opt.N_EnumValue_;
if (isfield(data, N_EnumKey) && isfield(data, N_EnumValue))
    newdata = cell(len, 1);
    N_EnumOrdered = opt.N_EnumOrdered_;
    for j = 1:len
        enumkeys = data(j).(N_EnumKey);
        if (~iscell(enumkeys))
            enumkeys = num2cell(enumkeys);
        end
        rawkeys = enumkeys;
        % ensure all keys are char strings (categorical requires string categories)
        for ki = 1:numel(enumkeys)
            ek = enumkeys{ki};
            if (iscell(ek) && numel(ek) == 1)
                ek = ek{1};
            end
            if (ischar(ek) || isa(ek, 'string'))
                enumkeys{ki} = char(ek);
            else
                enumkeys{ki} = num2str(ek);
            end
        end
        enumvals = data(j).(N_EnumValue);
        if (isstruct(enumvals))
            % the codes are an annotated array themselves (compressed, as the spec allows)
            enumvals = jdatadecode(enumvals, opt);
        end
        enumvals = double(enumvals);
        origsize = size(enumvals);
        valueset = 1:numel(enumkeys);
        isordered = isfield(data, N_EnumOrdered) && data(j).(N_EnumOrdered);
        if (exist('categorical') == 0)
            % Octave has no categorical: the values themselves, [] for a missing one (code 0)
            vals = cell(origsize);
            for k = 1:numel(enumvals)
                if (enumvals(k) >= 1 && enumvals(k) <= numel(rawkeys))
                    ek = rawkeys{enumvals(k)};
                    if (iscell(ek) && numel(ek) == 1)
                        ek = ek{1};
                    end
                    vals{k} = ek;
                end
            end
            newdata{j} = vals;
        elseif (isordered)
            newdata{j} = reshape(categorical(enumvals(:)', valueset, enumkeys, 'Ordinal', true), origsize);
        else
            newdata{j} = reshape(categorical(enumvals(:)', valueset, enumkeys), origsize);
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% handle graph data
N_GraphNodes = opt.N_GraphNodes_;
if (isfield(data, N_GraphNodes) && exist('graph', 'file') && exist('digraph', 'file'))
    newdata = cell(len, 1);
    isdirected = 1;
    N_GraphEdges = opt.N_GraphEdges_;
    N_GraphEdges0 = opt.N_GraphEdges0_;
    N_GraphMatrix = opt.N_GraphMatrix_;
    for j = 1:len
        nodedata = data(j).(N_GraphNodes);
        if (isstruct(nodedata))  % still annotated (a _MapData_ of named nodes, for one)
            nodedata = jdatadecode(nodedata, opt);
        end
        nodenames = {};
        if (isstruct(nodedata) && isscalar(nodedata) && all(structfun(@isstruct, nodedata)))
            % {"n1":{...},"n2":{...}}: a node per member, named by it
            nodenames = cellfun(@decodevarname, fieldnames(nodedata), 'UniformOutput', false);
            nodetable = table(nodenames(:), 'VariableNames', {'Name'});
        elseif (isstruct(nodedata))
            nodetable = struct2table(nodedata);
        elseif (isa(nodedata, 'containers.Map'))
            nodetable = [keys(nodedata); values(nodedata)];
            if (strcmp(nodedata.KeyType, 'char'))
                nodetable = table(nodetable(1, :)', nodetable(2, :)', 'VariableNames', {'Name', 'Data'});
            else
                nodetable = table(nodetable(2, :)', 'VariableNames', {'Data'});
            end
        else
            nodetable = table;
        end

        if (isfield(data, N_GraphEdges))
            edgedata = data(j).(N_GraphEdges);
        elseif (isfield(data, N_GraphEdges0))
            edgedata = data(j).(N_GraphEdges0);
            isdirected = 0;
        elseif (isfield(data, N_GraphMatrix))
            edgedata = jdatadecode(data(j).(N_GraphMatrix), opt);
        end

        if (exist('edgedata', 'var'))
            if (iscell(edgedata) && all(cellfun(@iscell, edgedata(:))))
                % [[1,2,{...}],...] as loadjson reads it: a cell per edge, made one row each
                edgedata = cellfun(@(e) reshape(e, 1, []), edgedata(:), 'UniformOutput', false);
                edgedata = vertcat(edgedata{:});
            end
            if (iscell(edgedata))
                endnodes = edgedata(:, 1:2);
                if (all(cellfun(@isnumeric, endnodes(:))))
                    endnodes = reshape([endnodes{:}], size(edgedata, 1), 2);
                else  % nodes named by text: concatenating them ran them together
                    endnodes = cellfun(@char, endnodes, 'UniformOutput', false);
                end
                weight = cell2mat(edgedata(:, 3:end));
                if (isstruct(weight) && isfield(weight, 'Weight'))
                    edgetable = table(endnodes, [weight.Weight]', 'VariableNames', {'EndNodes', 'Weight'});
                else  % an unweighted graph: its edges have no Weight
                    edgetable = table(endnodes, 'VariableNames', {'EndNodes'});
                end

                if (isdirected)
                    newdata{j} = digraph(edgetable, nodetable);
                else
                    newdata{j} = graph(edgetable, nodetable);
                end
            elseif (isnumeric(edgedata) && ndims(edgedata) == 2)  % an adjacency matrix
                if (~isempty(nodenames))
                    newdata{j} = digraph(edgedata, nodenames);
                else
                    newdata{j} = digraph(edgedata);  % (nodetable was a table: this test never held)
                end
            end
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% handle bytestream and arbitrary matlab objects
N_ByteStream = opt.N_ByteStream_;
N_DataInfo = opt.N_DataInfo_;
if (isfield(data, N_ByteStream))
    % a stream of bytes: Base64 text in JSON, a byte array (or a binary H) in BJData; a MATLAB
    % object's serialization when _DataInfo_ names its class, the bytes themselves otherwise
    newdata = cell(len, 1);
    for j = 1:len
        bytes = data(j).(N_ByteStream);
        if (isstruct(bytes))  % an annotated byte array, as UBJSON (no typed N-D array) writes it
            bytes = jdatadecode(bytes, opt);
        end
        if (ischar(bytes) || isa(bytes, 'string'))
            bytes = base64decode(char(bytes));
        end
        bytes = reshape(uint8(bytes), 1, []);
        if (isfield(data, N_DataInfo) && isstruct(data(j).(N_DataInfo)) && ...
            isfield(data(j).(N_DataInfo), 'MATLABObjectClass') && exist('getArrayFromByteStream'))
            newdata{j} = getArrayFromByteStream(bytes);
        else
            newdata{j} = bytes;
        end
    end
    if (len == 1)
        newdata = newdata{1};
    end
end

%% handle data link
N_DataLink = opt.N_DataLink_;
if (opt.maxlinklevel_ > 0 && isfield(data, N_DataLink))
    if (ischar(data.(N_DataLink)) && ~strncmp(data.(N_DataLink), '$', 1))  % (a "$..." link is within
        datalink = data.(N_DataLink);                                       % the document: kept, not fetched)
        if (regexp(datalink, '\:\$'))
            ref = regexp(datalink, '^(?<proto>[a-zA-Z]+://)*(?<path>.+)(?<delim>\:)()*(?<jsonpath>(?<=:)\$\d*\.*.*)*', 'names');
        else
            ref = regexp(datalink, '^(?<proto>[a-zA-Z]+://)*(?<path>.+)(?<delim>\:)*(?<jsonpath>(?<=:)\$\d*\..*)*', 'names');
        end
        if (~isempty(ref.path))
            uripath = [ref.proto ref.path];
            [newdata, fname] = jdlink(uripath);
            if (exist(fname, 'file'))
                opt.maxlinklevel_ = opt.maxlinklevel_ - 1;
                if (~isempty(ref.jsonpath))
                    newdata = linkeddata_(newdata, ref.jsonpath);
                end
            end
        end
    end
end

%% handle data schema
N_DataSchema = opt.N_DataSchema_;
if (isfield(data, N_DataSchema) && ~isempty(data.(N_DataSchema)))
    if (~isa(newdata, 'jdict'))
        newdata = jdict(newdata);
    end
    newdata.setschema(data.(N_DataSchema));
end

end

%% -------------------------------------------------------------------------
function val = linkeddata_(data, jpath)
%
% Take the linked data out of the file jdlink has just fetched.
%
% A _DataLink_ with a path names the place in the *document* that the file
% fills in:
%
%     ...&file=mesh.bmsh:$.MeshNode._ArrayZipData_
%
% and what the file has at that place is not the payload but the array
% itself -- one step up, at $.MeshNode.  A .bmsh is BJData, where a typed
% array is a native thing and not a _ArrayZipData_ annotation at all, so the
% last step of that path exists in no copy of the file, decoded or raw.
% Asking for it as written raised "json path segment _ArrayZipData_ can not
% be found in the input object", and the error took the whole document's
% decoding with it: a dataset whose arrays live in files beside it came back
% as a struct of _Array*_ headers.
%
% So the payload's own step comes off, and the path as written is tried only
% if what is left finds nothing -- for a file that does carry the raw
% payload at that path.
%
trimmed = regexprep(jpath, '\.(_ArrayZipData_|_ArrayData_|_ByteStream_)$', '');
if (strcmp(trimmed, jpath))
    val = jsonpath(data, jpath);
    return
end

try
    val = jsonpath(data, trimmed);
catch
    val = jsonpath(data, jpath);
end

end

%% -------------------------------------------------------------------------
function buf = unshuffle_(buf, nbyte)
% undo the byte shuffle of _ArrayShuffle_: the shuffled stream holds byte 1
% of every element, then byte 2 of every element, and so on; a payload whose
% length is not a multiple of the element size was stored unshuffled
buf = buf(:)';
if (nbyte > 1 && mod(numel(buf), nbyte) == 0)
    buf = reshape(reshape(buf, [], nbyte).', 1, []);
end
end

%% -------------------------------------------------------------------------
function tf = flag_(v)
% a JData flag (_ArrayIsComplex_, _ArrayIsSparse_): a boolean, or one in a one-element list as
% savejson/savebj write it with SingletArray ([true])
if (iscell(v) && numel(v) == 1)
    v = v{1};
end
tf = ~isempty(v) && (islogical(v) || isnumeric(v)) && logical(v(1));
end

%% -------------------------------------------------------------------------
function tab = jdatatable_(cols, raw, opt)
% a decoded _TableData_ as a MATLAB table: a struct of columns (a 1-D column, decoded as a
% row, becomes a table variable; an n-by-k column stays n-by-k) or an array of records;
% _TableRows_ become the row names, _TableIndex_ and _TableSortOrder_ are kept in UserData
if (isstruct(cols) && numel(cols) == 1)
    names = fieldnames(cols);
    tab = table();
    for i = 1:numel(names)
        v = cols.(names{i});
        if (isvector(v) || isempty(v))
            v = v(:);
        end
        tab.(names{i}) = v;
    end
    try
        tab.Properties.VariableNames = cellfun(@decodevarname, names(:)', 'UniformOutput', false);
    catch
    end
elseif (isstruct(cols))
    tab = struct2table(cols(:));
else
    error('jdatadecode:table', '_TableData_ is neither columns nor records');
end
if (isfield(raw, opt.N_TableRows_) && ~isempty(raw.(opt.N_TableRows_)))
    rows = jdatadecode(raw.(opt.N_TableRows_), opt);
    if (isnumeric(rows))
        rows = arrayfun(@num2str, rows, 'UniformOutput', false);
    end
    tab.Properties.RowNames = rows(:);
end
if (isfield(raw, opt.N_TableIndex_) && ~isempty(raw.(opt.N_TableIndex_)))
    tab.Properties.UserData = struct('TableIndex', {raw.(opt.N_TableIndex_)});
end
if (isfield(raw, opt.N_TableSortOrder_) && ~isempty(raw.(opt.N_TableSortOrder_)))
    if (isempty(tab.Properties.UserData))
        tab.Properties.UserData = struct;
    end
    tab.Properties.UserData.TableSortOrder = raw.(opt.N_TableSortOrder_);
end
end

%% -------------------------------------------------------------------------
function tf = bigendian_()
% whether this machine is big-endian
persistent big
if (isempty(big))
    [~, ~, e] = computer;
    big = (e == 'B');
end
tf = big;
end

%% -------------------------------------------------------------------------
function raw = chunktile_(elem, n, nre, arraytype, decompfun, decodeparam, unb64, fillval, swapend)
% one chunk element as the serialized buffer of its tile, n numbers of which the first nre are real
% parts (the rest are the imaginary parts of a complex array): a compressed byte string (BJData) or
% Base64 string (JSON); or (chunk extension 4.3) null, an unwritten tile of _ArrayFillValue_ (or 0);
% a number, a tile of that constant; or an array of n numbers, the tile itself, uncompressed
% (a raw tile is never uint8 in BJData, and a JSON one reads as doubles)
if (ischar(elem) || isa(elem, 'string') || isa(elem, 'uint8'))
    if (isa(elem, 'uint8'))
        blob = reshape(elem, 1, []);
    else
        blob = reshape(uint8(char(elem)), 1, []);
        if (unb64)
            blob = base64decode(blob);
        end
    end
    raw = typecast(decompfun(blob, decodeparam{:}), arraytype);
    return
end
if (iscell(elem))
    if (~all(cellfun(@(x) (isnumeric(x) || islogical(x)) && isscalar(x), elem)))
        error('a raw chunk must hold numbers');
    end
    elem = cellfun(@double, elem);   % (a list of numbers left as a cell)
end
if (numel(elem) == n && n > 0 && ~isempty(elem))
    raw = cast(reshape(elem, 1, []), arraytype);
elseif (isempty(elem) || isscalar(elem))
    v = elem;
    if (isempty(v))
        v = fillval;
        if (isempty(v))
            v = 0;
        end
    end
    raw = zeros(1, n, arraytype);
    raw(1:nre) = cast(v(1), arraytype);
else
    error('a chunk of %d numbers for a tile of %d', numel(elem), n);
end
if (swapend)
    raw = swapbytes(raw);   % (reversed again with the compressed tiles, which hold the stored order)
end
end

%% -------------------------------------------------------------------------

function blob = zipdecchain_(blob, methods)
% the bytes of a payload compressed by several codecs: decoded from the first (left-most) in
% the list to the last
for k = 1:numel(methods)
    m = methods{k};
    if (~isempty(regexp(m, '^blosc2', 'once')))
        blob = blosc2decode(blob, m);
    else
        blob = feval([m 'decode'], blob);
    end
    blob = reshape(uint8(blob), 1, []);
end
end

%% -------------------------------------------------------------------------

function c = chunklist_(z, ntiles)
% _ArrayZipData_ of a chunked array as one cell per tile
if (iscell(z))
    c = reshape(z, 1, []);
elseif (ntiles > 1 && size(z, 1) == ntiles)
    c = num2cell(z, 2)';                % equal raw tiles, one per row
elseif (numel(z) == ntiles)
    c = num2cell(reshape(z, 1, []));    % constant tiles
elseif (ntiles == 1)
    c = {z};
else
    error('_ArrayZipData_ has %d chunks for %d tiles', numel(z), ntiles);
end
if (numel(c) ~= ntiles)
    error('_ArrayZipData_ has %d chunks for %d tiles', numel(c), ntiles);
end
end

%% -------------------------------------------------------------------------

function blob = rebase64_(blob, nelem, arraytype)
% the bytes of a "base64" payload Base64-encoded a second time, decoded again when their count
% is not the array's and the second decode gives exactly that
try
    nbytes = nelem * numel(typecast(zeros(1, 1, arraytype), 'uint8'));
catch
    return
end
blob = reshape(uint8(blob), 1, []);
if (numel(blob) == nbytes || mod(numel(blob), 4) ~= 0)
    return
end
c = char(blob);
if (all(isstrprop(c, 'alphanum') | c == '+' | c == '/' | c == '='))
    again = reshape(uint8(base64decode(c)), 1, []);
    if (numel(again) == nbytes)
        blob = again;
    end
end
end

%% -------------------------------------------------------------------------

function A = bandmatrix_(data, nrows, arraysize, kd)
% a band matrix from its storage (LAPACK's, as the spec has it): nrows rows of equal width in
% row-major order, row r holding diagonal kd(r) (column - row), each element in its own column
m = double(arraysize(1));
n = double(arraysize(2));
if (numel(kd) ~= nrows)
    error('_ArrayShape_: %d band rows for %d diagonals', nrows, numel(kd));
end
rows = reshape(double(data(:)), [], nrows).';
w = size(rows, 2);
ii = [];
jj = [];
vv = [];
for r = 1:nrows
    j = max(1, 1 + kd(r)):min([n, m + kd(r), w]);
    ii = [ii, j - kd(r)]; %#ok<AGROW>
    jj = [jj, j]; %#ok<AGROW>
    vv = [vv, rows(r, j)]; %#ok<AGROW>
end
A = sparse(ii, jj, vv, m, n);
end

%% -------------------------------------------------------------------------

function [names, types] = tablenames_(items)
% _TableCols_/_TableRows_: names, or {"DataName": ..., "DataType": ...} records
if (isstruct(items) || isnumeric(items))
    items = num2cell(items);  % (records, or numbers as names: one each)
elseif (~iscell(items))
    items = {items};
end
names = cell(1, numel(items));
types = cell(1, numel(items));
for k = 1:numel(items)
    it = items{k};
    if (isstruct(it))
        if (isfield(it, 'DataName'))
            names{k} = char(it.DataName);
        end
        if (isfield(it, 'DataType'))
            types{k} = char(it.DataType);
        end
    elseif (isnumeric(it))
        names{k} = num2str(it);
    else
        names{k} = char(it);
    end
end
names = names(:)';
end

%% -------------------------------------------------------------------------

function col = tablecast_(col, type)
% a table column of the "DataType" of its _TableCols_ record (the numeric _ArrayType_ names, "bool")
if (~ischar(type) || isempty(type))
    return
end
switch type
    case {'float16', 'half', 'float32', 'single'}
        type = 'single';
    case 'float64'
        type = 'double';
    case 'bool'
        type = 'logical';
end
if (~any(strcmp(type, {'double', 'single', 'logical', 'int8', 'uint8', 'int16', 'uint16', ...
                       'int32', 'uint32', 'int64', 'uint64'})))
    return
end
if (iscell(col))
    if (~all(cellfun(@(x) (isnumeric(x) || islogical(x)) && isscalar(x), col)))
        return
    end
    col = cellfun(@double, col);
end
if (strcmp(type, 'logical'))
    col = logical(col);
else
    col = cast(col, type);
end
end

%% -------------------------------------------------------------------------

function [key, val] = mappairs_(pairs)
% _MapData_ is [[key, value], ...]: read as a cell of 2-element cells, an N-by-2 cell or array
key = {};
val = {};
if (isempty(pairs))
    return
end
if (~iscell(pairs))
    pairs = num2cell(pairs);
end
if (any(cellfun(@iscell, pairs(:))))
    % (a pair of two numbers may have been read as a 2-element array)
    num2 = cellfun(@(p) ~iscell(p) && numel(p) == 2, pairs);
    pairs(num2) = cellfun(@num2cell, pairs(num2), 'UniformOutput', false);
end
if (all(cellfun(@iscell, pairs(:))))
    key = cellfun(@(p) p{1}, pairs(:)', 'UniformOutput', false);
    val = cellfun(@(p) p{2}, pairs(:)', 'UniformOutput', false);
elseif (size(pairs, 2) == 2)
    key = pairs(:, 1)';
    val = pairs(:, 2)';
else
    error('_MapData_ must be a list of [key, value] pairs');
end
end

%% -------------------------------------------------------------------------

function s = shapename_(shape)
% the name of an _ArrayShape_ ("zero", or the first of {"band", 1, 2})
s = shape;
if (iscell(s))
    s = s{1};
end
if (~ischar(s))
    s = '';
end
end

%% -------------------------------------------------------------------------
function txt = chartext_(v)
% The text of char data. The JData spec's char is 8-bit, the UTF-8 bytes of
% the text: a row of bytes forming valid UTF-8 is that text. Any other row
% (earlier jsonlab in MATLAB wrote one byte, or one number, per UTF-16 code
% unit) is read as one code point per element. A matrix is read row by row:
% a char matrix when the rows' lengths agree, else a cell column of strings.
% An N-D array is read the same way, each v(i,:,k,...) as a row
if (isempty(v))
    txt = char(v);
    return
end
isoct = isoctavemesh;
sz = size(v);
order = [1, 3:numel(sz), 2];
flat = reshape(permute(v, order), [], sz(2));
rows = cell(size(flat, 1), 1);
for i = 1:size(flat, 1)
    rows{i} = utf8text_(double(flat(i, :)), isoct);
end
len = cellfun('length', rows);
if (numel(rows) == 1)
    txt = rows{1};
elseif (all(len == len(1)))
    txt = ipermute(reshape(vertcat(rows{:}), [sz(1), sz(3:end), len(1)]), order);
else
    txt = reshape(rows, [sz(1), 1, sz(3:end)]);
end

end

%% -------------------------------------------------------------------------
function txt = utf8text_(b, isoct)
% a row of char data as text (see chartext_)
if (all(b >= 0 & b < 128 & b == fix(b)))
    txt = char(b);
    return
end
if (~(all(b >= 0 & b <= 255 & b == fix(b)) && isutf8_(b)))
    b = cp2utf8_(b);
end
if (isoct)
    txt = char(b);  % Octave's chars are the UTF-8 bytes
else
    txt = native2unicode(uint8(b), 'UTF-8');
end

end

%% -------------------------------------------------------------------------
function ok = isutf8_(b)
% whether bytes are valid UTF-8 (RFC 3629: no overlong forms, surrogates or
% code points past U+10FFFF)
ok = false;
n = numel(b);
k = 1;
while (k <= n)
    c = b(k);
    if (c < 128)
        k = k + 1;
        continue
    end
    lo = 128;
    hi = 191;
    if (c >= 194 && c <= 223)
        m = 1;
    elseif (c >= 224 && c <= 239)
        m = 2;
        lo = 128 + 32 * (c == 224);
        hi = 191 - 32 * (c == 237);
    elseif (c >= 240 && c <= 244)
        m = 3;
        lo = 128 + 16 * (c == 240);
        hi = 191 - 48 * (c == 244);
    else
        return
    end
    if (k + m > n || b(k + 1) < lo || b(k + 1) > hi || any(b(k + 2:k + m) < 128 | b(k + 2:k + m) > 191))
        return
    end
    k = k + m + 1;
end
ok = true;

end

%% -------------------------------------------------------------------------
function b = cp2utf8_(v)
% UTF-8 bytes of code points (Latin-1 bytes and UTF-16 units): surrogate pairs
% joined; an unpaired surrogate or a value that is no code point is U+FFFD
v = double(v(:)');
pair = find(v(1:end - 1) >= 55296 & v(1:end - 1) <= 56319 & v(2:end) >= 56320 & v(2:end) <= 57343);
v(pair) = 65536 + (v(pair) - 55296) * 1024 + (v(pair + 1) - 56320);
v(pair + 1) = [];
v(v < 0 | v > 1114111 | v ~= fix(v) | (v >= 55296 & v <= 57343)) = 65533;
len = 1 + (v >= 128) + (v >= 2048) + (v >= 65536);
B = zeros(4, numel(v));
B(1, :) = v .* (len == 1) + (192 + floor(v / 64)) .* (len == 2) + (224 + floor(v / 4096)) .* (len == 3) + ...
          (240 + floor(v / 262144)) .* (len == 4);
B(2, :) = 128 + mod(floor(v ./ 64.^(len - 2)), 64);
B(3, :) = 128 + mod(floor(v ./ 64.^(len - 3)), 64);
B(4, :) = 128 + mod(v, 64);
B(len < (1:4)') = -1;
b = B(B >= 0)';
end
