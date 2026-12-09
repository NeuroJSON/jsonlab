function bytestream = savenifti(img, filename, varargin)
%
%    savenifti(img, filename)
%        or
%    savenifti(img, filename, rawhdr)
%    savenifti(img, filename, rawhdr, extension)
%    savenifti(img, filename, 'nifti2')
%    bytestream=savenifti(img)
%
%    Write an image to a NIfTI (*.nii) or compressed NIfTI file (.nii.gz)
%
%    author: Qianqian Fang (q.fang <at> neu.edu)
%
%    input:
%        img: this is a numerical array to be stored in the NIfTI file
%        filename: output file name, can have a suffix of '.nii' or '.nii.gz'
%                 if a .gz suffix is used, this function needs the JSONLab
%                 (https://github.com/NeuroJSON/jsonlab) and ZMat (https://github.com/NeuroJSON/zmat)
%                 to perform the compression.
%        rawhdr (optional): a struct, as a pre-created/loaded NIfTI header data structure
%                if rawhdr is 'nifti1' or 'nifti2', this function calls
%                nifticreate to create a default header.
%        extension (optional): a cell array of the NIfTI header extensions to
%                write after the header, each a struct with Type (ecode) and
%                x0x5F_ByteStream_ (the bytes), as nii2jnii's NIFTIExtension.
%                The header's extension flag, vox_offset and magic ("n+1",
%                one file) are set to match what is written.
%    output:
%        bytestream (optional): the output file byte stream. it only returns this output if
%                no filename is given.
%
%    example:
%        a=single(rand(10,20,30));
%        savenifti(a,'randnii.nii');
%        savenifti(a,'randnii2.nii.gz','nifti2'); % needs zmat
%
%
%    this file is part of JNIfTI specification: https://github.com/NeuroJSON/jnifty
%
%    License: Apache 2.0, see https://github.com/NeuroJSON/jnifty for details
%

if (~isempty(varargin))
    if (isstruct(varargin{1}))
        header = varargin{1};
    elseif (ischar(varargin{1}))
        header = nifticreate(img, varargin{1});
    end
else
    header = nifticreate(img);
end

% the NIfTI extensions, each esize (a multiple of 16), ecode and the padded data
ext = {};
if (length(varargin) > 1 && iscell(varargin{2}))
    ext = varargin{2};
end
extbuf = uint8([]);
for i = 1:numel(ext)
    data = uint8([]);
    etype = 0;
    if (isstruct(ext{i}))
        if (isfield(ext{i}, 'x0x5F_ByteStream_'))
            data = uint8(ext{i}.x0x5F_ByteStream_(:)');
        end
        if (isfield(ext{i}, 'Type'))
            etype = double(ext{i}.Type);
        end
    end
    esize = ceil((8 + numel(data)) / 16) * 16;
    extbuf = [extbuf, typecast(int32([esize, etype]), 'uint8'), data, zeros(1, esize - 8 - numel(data), 'uint8')];
end

% the data follows the header and these extensions in one file: a loaded
% header's extension flag, vox_offset and magic describe the file it came from
if (isfield(header, 'extension') && isfield(header, 'vox_offset') && isfield(header, 'sizeof_hdr'))
    header.extension(:) = 0;
    header.extension(1) = ~isempty(extbuf);
    header.vox_offset = cast(double(header.sizeof_hdr) + 4 + numel(extbuf), class(header.vox_offset));
end
if (isfield(header, 'magic') && header.magic(1) == 'n' && header.magic(2) == 'i')
    header.magic(2) = cast('+', class(header.magic));
end

names = fieldnames(header);
buf = [];
for i = 1:length(names)
    buf = [buf, typecast(header.(names{i}), 'uint8')];
end

if (length(buf) ~= 352 && length(buf) ~= 544)
    error('incorrect nifti-1/2 header %d', length(buf));
end

buf = [buf, extbuf, typecast(img(:)', 'uint8')];

if (nargin < 2 || isempty(filename))  % bytestream=savenifti(img): no file
    bytestream = buf;
    return
end

if (regexp(filename, '\.[Gg][Zz]$'))
    buf = gzipencode(buf);
end

fid = fopen(filename, 'wb');
if (fid == -1)
    error('can not write to the specified file');
end
fwrite(fid, buf);
fclose(fid);
