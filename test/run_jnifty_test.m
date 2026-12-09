function run_jnifty_test(tests)
%
% run_jnifty_test
%   or
% run_jnifty_test(tests)
% run_jnifty_test({'create','order','roundtrip','readers','analyze','extension',...
%                  'bigendian','jnii2nii','header','affine','scale'})
%
% Unit tests for the JNIfTI toolbox (JNIFTY): NIfTI-1/2 and Analyze 7.5
% readers and writers, and the conversion to/from JNIfTI structures.
% Ported from the PyJData NIfTI tests (test/testnifti.py and the TestJnifti
% class in test/test_cov_formats.py, https://github.com/NeuroJSON/pyjdata).
%
% author: Qianqian Fang (q.fang <at> neu.edu)
%
% input:
%      tests: a cell array of strings, possible elements include
%         'create':    nifticreate NIfTI-1/NIfTI-2 headers
%         'order':     column-major voxel order of hand-built files
%         'roundtrip': savenifti/nii2jnii for many types and shapes, .nii and .nii.gz
%         'readers':   nii2jnii output formats, loadnifti/loadjnifti, bad inputs
%         'analyze':   Analyze 7.5 .hdr/.img pairs, plain and gzipped
%         'extension': NIfTI header extensions, NIfTI-2, truncated files
%         'bigendian': big-endian files (header, data and extension byte swaps)
%         'jnii2nii':  jnii2nii/jnifticreate/savejnifti
%         'header':    jnii2nii writes a header that follows the data
%         'affine':    Affine from the sform, else the qform, else pixdim
%         'scale':     the 'ApplyScale' option (scl_slope/scl_inter)
%
%    The test errors at the end if any check failed.
%
% this file is part of JNIfTI specification: https://github.com/NeuroJSON/jnifty
% and of JSONLab (https://github.com/NeuroJSON/jsonlab), run by run_jsonlab_test({'nifti'})
%
% License: Apache 2.0, see https://github.com/NeuroJSON/jnifty for details
%

if (nargin == 0)
    tests = {'create', 'order', 'roundtrip', 'readers', 'analyze', 'extension', ...
             'bigendian', 'jnii2nii', 'header', 'affine', 'scale'};
end

tmp = tempname;
mkdir(tmp);
cleaner = onCleanup(@() rmdir(tmp, 's'));
fn = @(name) fullfile(tmp, name);

global JNIFTY_TEST_FAIL JNIFTY_TEST_COUNT
JNIFTY_TEST_FAIL = 0;
JNIFTY_TEST_COUNT = 0;

%%
if (ismember('create', tests))
    banner('nifticreate');
    h = nifticreate(single(ones(4, 5, 6)));
    check('nifti1 header is 348+4 bytes', numel(hdrbytes(h, false)) == 352);
    check('nifti1 dim', isequal(double(h.dim(:)'), [3 4 5 6 1 1 1 1]) && isa(h.dim, 'uint16'));
    check('nifti1 sizeof_hdr', h.sizeof_hdr == 348);
    check('nifti1 srow', isequal(double(h.srow_x(:)'), [1 0 0 0]) && isequal(double(h.srow_z(:)'), [0 0 1 0]));
    check('nifti1 datatype single', h.datatype == 16 && h.bitpix == 32);
    h = nifticreate(int32(ones(4, 5, 6)), 'nifti2');
    check('nifti2 header is 540+4 bytes', numel(hdrbytes(h, false)) == 544);
    check('nifti2 sizeof_hdr', h.sizeof_hdr == 540);
    check('nifti2 dim', isequal(double(h.dim(:)'), [3 4 5 6 1 1 1 1]) && isa(h.dim, 'int64'));
    check('nifti2 magic', strcmp(char(h.magic(1:3)), 'ni2'));
    check('nifti2 datatype int32', h.datatype == 8 && isa(h.datatype, 'int16'));
    check('nifti2 pixdim double', isa(h.pixdim, 'double'));
end

%%
if (ismember('order', tests))
    banner('voxel order');
    cases = {[2 3 4], [3 4 5], [2 7 3], [3 4 5 6], [11 13]};
    for i = 1:length(cases)
        sz = cases{i};
        expected = reshape(int16(0:prod(sz) - 1), sz);
        h = nifticreate(expected);
        writeraw(fn('order.nii'), hdrbytes(h, false), [], typecast(expected(:)', 'uint8'));
        got = nii2jnii(fn('order.nii'));
        check(sprintf('column-major payload %s', mat2str(sz)), isequal(got.NIFTIData, expected));
    end
    got = nii2jnii(fn('order.nii'));
    check('x is the fastest axis', got.NIFTIData(2, 1) == 1 && got.NIFTIData(1, 2) == 11);
end

%%
if (ismember('roundtrip', tests))
    banner('savenifti/nii2jnii round trip');
    types = {'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32', 'int64', 'uint64', 'single', 'double'};
    shapes = {[2 3 4], [5 6 7 8], [11 13]};
    for i = 1:length(types)
        for j = 1:length(shapes)
            data = cast(reshape(mod(0:prod(shapes{j}) - 1, 100), shapes{j}), types{i});
            for ext = {'.nii', '.nii.gz'}
                savenifti(data, fn(['rt' ext{1}]));
                got = nii2jnii(fn(['rt' ext{1}]));
                check(sprintf('%s %s %s', types{i}, mat2str(shapes{j}), ext{1}), ...
                      isequal(got.NIFTIData, data) && isa(got.NIFTIData, types{i}));
            end
        end
    end
    savenifti(single(magic(4)), fn('n2.nii'), 'nifti2');
    got = nii2jnii(fn('n2.nii'));
    check('nifti2 round trip', isequal(got.NIFTIData, single(magic(4))) && got.NIFTIHeader.NIIHeaderSize == 540);
end

%%
if (ismember('readers', tests))
    banner('readers');
    img = reshape(int16(0:23), 2, 3, 4);
    for ext = {'.nii', '.nii.gz'}
        f = fn(['a' ext{1}]);
        savenifti(img, f);
        check(['nii2jnii ' ext{1}], isequal(getfield(nii2jnii(f), 'NIFTIData'), img));
        hdr = nii2jnii(f, 'niiheader');
        check(['niiheader ' ext{1}], hdr.hdr.dim(2) == 2 && ~isfield(hdr, 'img'));
        nii = nii2jnii(f, 'nii');
        check(['nii format ' ext{1}], isequal(nii.img, img) && strcmp(nii.datatype, 'int16'));
        check(['loadnifti ' ext{1}], isequal(getfield(loadnifti(f), 'NIFTIData'), img));
        check(['loadjnifti ' ext{1}], isequal(getfield(loadjnifti(f), 'NIFTIData'), img));
    end
    check('nii2jnii rejects a .txt file', raises(@() nii2jnii(fn('a.txt'))));
    check('loadjnifti rejects a .txt file', raises(@() loadjnifti(fn('a.txt'))));
    fid = fopen(fn('empty.nii'), 'wb');
    fclose(fid);
    check('nii2jnii rejects an empty file', raises(@() nii2jnii(fn('empty.nii'))));
end

%%
if (ismember('analyze', tests))
    banner('Analyze 7.5 .hdr/.img');
    img = reshape(uint8(0:7), 2, 2, 2);
    blob = savenifti(img);
    writeraw(fn('p.hdr'), blob(1:352), [], []);
    writeraw(fn('p.img'), blob(353:end), [], []);
    check('read from .img', isequal(getfield(nii2jnii(fn('p.img')), 'NIFTIData'), img));
    check('read from .hdr', isequal(getfield(nii2jnii(fn('p.hdr')), 'NIFTIData'), img));
    writeraw(fn('q.hdr.gz'), gzipencode(blob(1:352)), [], []);
    writeraw(fn('q.img.gz'), gzipencode(blob(353:end)), [], []);
    check('read from .img.gz', isequal(getfield(nii2jnii(fn('q.img.gz')), 'NIFTIData'), img));
    hdr = nii2jnii(fn('q.img.gz'), 'niiheader');
    check('header from .img.gz', hdr.hdr.dim(1) == 3);
end

%%
if (ismember('extension', tests))
    banner('header extensions');
    img = reshape(single(0:5), 1, 2, 3);
    h = nifticreate(img);
    h.vox_offset = cast(352 + 16, class(h.vox_offset));
    h.extension = cast([1 0 0 0], class(h.extension));
    ext = [typecast(int32([16 6]), 'uint8'), uint8('abcdefgh')];
    writeraw(fn('le.nii'), hdrbytes(h, false), ext, typecast(img(:)', 'uint8'));
    for f = {'le.nii', 'le.nii.gz'}
        if (strcmp(f{1}, 'le.nii.gz'))
            writeraw(fn(f{1}), gzipencode(readraw(fn('le.nii'))), [], []);
        end
        j = nii2jnii(fn(f{1}));
        check(['extension parsed: ' f{1}], isfield(j, 'NIFTIExtension') && numel(j.NIFTIExtension) == 1);
        check(['extension type/size: ' f{1}], j.NIFTIExtension{1}.Type == 6 && j.NIFTIExtension{1}.Size == 8);
        check(['extension bytes: ' f{1}], isequal(char(j.NIFTIExtension{1}.x0x5F_ByteStream_(:)'), 'abcdefgh'));
        check(['data after extension: ' f{1}], isequal(j.NIFTIData, img));
    end
    % an extension ending exactly at vox_offset is kept, a corrupt (zero) esize stops the scan
    b = readraw(fn('le.nii'));
    b(353:356) = 0;
    writeraw(fn('z.nii'), b, [], []);
    check('zero esize does not hang', isequal(getfield(nii2jnii(fn('z.nii')), 'NIFTIData'), img));
    % truncated payload and header
    b = readraw(fn('le.nii'));
    writeraw(fn('short.nii'), b(1:end - 4), [], []);
    check('truncated payload is an error', raises(@() nii2jnii(fn('short.nii'))));
    writeraw(fn('short2.nii'), b(1:200), [], []);
    check('truncated header is an error', raises(@() nii2jnii(fn('short2.nii'))));
    % nifti-2, plain and gzipped
    savenifti(img, fn('n2.nii.gz'), 'nifti2');
    j = nii2jnii(fn('n2.nii.gz'));
    check('nifti2 .nii.gz', isequal(j.NIFTIData, img) && j.NIFTIHeader.NIIHeaderSize == 540);
    % savenifti writes an extension cell
    savenifti(img, fn('w.nii'), nifticreate(img), {struct('Type', 4, 'x0x5F_ByteStream_', uint8('hello'))});
    b = readraw(fn('w.nii'));
    check('savenifti extension flag and vox_offset', b(349) == 1 && typecast(b(109:112), 'single') == 368);
    j = nii2jnii(fn('w.nii'));
    check('savenifti extension read back', strncmp(char(j.NIFTIExtension{1}.x0x5F_ByteStream_(:)'), 'hello', 5) && ...
          isequal(j.NIFTIData, img));
end

%%
if (ismember('bigendian', tests))
    banner('big-endian files');
    types = {'int16', 'uint16', 'int32', 'single', 'double'};
    for i = 1:length(types)
        vals = [-3 -2 -1 0 1 2 300 1000 7 8 9 10];
        if (strncmp(types{i}, 'u', 1))
            vals = abs(vals);
        end
        img = cast(reshape(vals, 2, 3, 2), types{i});
        h = nifticreate(img);
        h.vox_offset = cast(352 + 16, class(h.vox_offset));
        h.extension = cast([1 0 0 0], class(h.extension));
        ext = [typecast(swapbytes(int32([16 6])), 'uint8'), uint8('abcdefgh')];
        writeraw(fn('be.nii'), hdrbytes(h, true), ext, typecast(swapbytes(img(:)'), 'uint8'));
        writeraw(fn('be.nii.gz'), gzipencode(readraw(fn('be.nii'))), [], []);
        for f = {'be.nii', 'be.nii.gz'}
            j = nii2jnii(fn(f{1}));
            check(sprintf('big-endian %s %s data', types{i}, f{1}), isequal(j.NIFTIData, img));
            check(sprintf('big-endian %s %s extension', types{i}, f{1}), ...
                  j.NIFTIExtension{1}.Type == 6 && j.NIFTIExtension{1}.Size == 8);
            check(sprintf('big-endian %s %s endian', types{i}, f{1}), strcmp(j.NIFTIHeader.NIIEndian_, 'big'));
        end
    end
    j = nii2jnii(fn('rt.nii'));
    check('native file endian name', any(strcmp(j.NIFTIHeader.NIIEndian_, {'little', 'big'})));
end

%%
if (ismember('jnii2nii', tests))
    banner('jnii2nii/jnifticreate/savejnifti');
    img = reshape(uint8(0:5), 2, 3);
    savenifti(img, fn('src.nii'));
    j = nii2jnii(fn('src.nii'));
    j.NIFTIExtension = {struct('Size', 8, 'Type', 6, 'x0x5F_ByteStream_', uint8('12345678'))};
    jnii2nii(j, fn('out.nii'));
    o = nii2jnii(fn('out.nii'));
    check('jnii2nii data', isequal(o.NIFTIData, img));
    check('jnii2nii extension', numel(o.NIFTIExtension) == 1 && o.NIFTIExtension{1}.Type == 6);
    nii = jnii2nii(j);
    check('jnii2nii returns a nii struct', isequal(nii.img, img) && nii.hdr.sizeof_hdr == 348);
    j2 = j;
    j2.NIFTIHeader.NIIFormat = 'ni2';
    check('NIIFormat ni2 writes nifti-2', getfield(getfield(jnii2nii(j2), 'hdr'), 'sizeof_hdr') == 540);
    c = jnifticreate(img, 'Description', 'test');
    check('jnifticreate Dim', isequal(double(c.NIFTIHeader.Dim(:)'), [2 3]));
    check('jnifticreate Description', strcmp(c.NIFTIHeader.Description, 'test'));
    c = jnifticreate(ones(2, 2));
    check('jnifticreate double BitDepth', c.NIFTIHeader.BitDepth == 64);
    if (exist('savejson', 'file') && exist('loadjson', 'file'))
        savejnifti(j, fn('o.jnii'));
        check('savejnifti/loadjnifti .jnii', isfield(loadjnifti(fn('o.jnii')), 'NIFTIHeader'));
        check('jnii2nii from a .jnii file', isequal(getfield(jnii2nii(fn('o.jnii')), 'img'), img));
    else
        fprintf('  (skipped .jnii: savejson/loadjson from JSONLab not found)\n');
    end
    if (exist('savebj', 'file') && exist('loadbj', 'file'))
        savejnifti(j, fn('o.bnii'));
        check('savejnifti/loadjnifti .bnii', isfield(loadjnifti(fn('o.bnii')), 'NIFTIHeader'));
    else
        fprintf('  (skipped .bnii: savebj/loadbj from JSONLab not found)\n');
    end
end

%%
if (ismember('header', tests))
    banner('jnii2nii writes a header that follows the data');
    img = reshape(uint8(0:4 * 5 * 6 - 1), 4, 5, 6);
    aff = [0.9 0 0 -10; 0 1.1 0 20; 0 0 1.3 -5];
    src = jnifticreate(img, 'VoxelSize', [0.9 1.1 1.3], 'Affine', aff);
    src.NIFTIExtension = {struct('Size', 5, 'Type', 4, 'x0x5F_ByteStream_', uint8('hello'))};
    jnii2nii(src, fn('e.nii'));
    b = readraw(fn('e.nii'));
    pixdim = typecast(b(77:108), 'single');
    check('all voxel sizes, qfac +1', max(abs(double(pixdim(1:4)) - [1 0.9 1.1 1.3])) < 1e-6);
    check('extension flag set', b(349) == 1);
    check('vox_offset past the extension', typecast(b(109:112), 'single') == 352 + 16);
    check('magic n+1', isequal(char(b(345:348)), ['n+1' char(0)]));
    back = nii2jnii(fn('e.nii'));
    check('data read back', isequal(back.NIFTIData, img));
    check('extension read back', strncmp(char(back.NIFTIExtension{1}.x0x5F_ByteStream_(:)'), 'hello', 5));
    check('affine read back', max(abs(back.NIFTIHeader.Affine(:) - aff(:))) < 1e-5);

    % a header read from a file with an extension, now on data without one,
    % of another size and type
    back = rmfield(back, 'NIFTIExtension');
    tpm = single(reshape(mod(0:4 * 5 * 6 * 3 - 1, 17) / 17, 4, 5, 6, 3));
    back.NIFTIData = tpm;
    jnii2nii(back, fn('t.nii.gz'));
    t = nii2jnii(fn('t.nii.gz'));
    check('4D float on a uint8 header', isequal(t.NIFTIData, tpm));
    check('DataType follows the data', strcmp(t.NIFTIHeader.DataType, 'single'));
    check('stale vox_offset not copied', t.NIFTIHeader.NIIByteOffset == 352);
    check('no extension', ~isfield(t, 'NIFTIExtension'));
    check('voxel sizes kept', max(abs(double(t.NIFTIHeader.VoxelSize(1:3)) - [0.9 1.1 1.3])) < 1e-6);

    c = jnifticreate(tpm);
    check('jnifticreate DataType', strcmp(c.NIFTIHeader.DataType, 'single'));
    jnii2nii(c, fn('c.nii'));
    check('jnifticreate written and read', isequal(getfield(nii2jnii(fn('c.nii')), 'NIFTIData'), tpm));
end

%%
if (ismember('affine', tests))
    banner('affine: sform, else qform, else pixdim');
    img = reshape(int16(0:23), 2, 3, 4) - 5;
    s = sqrt(0.5);  % 90 degrees about z, qfac -1
    f = writehdr(fn('q.nii'), img, 'sform_code', 0, 'qform_code', 1, 'quatern_b', 0, 'quatern_c', 0, ...
                 'quatern_d', s, 'qoffset_x', 10, 'qoffset_y', 20, 'qoffset_z', 30, ...
                 'pixdim', [-1 2 3 4 0 0 0 0]);
    want = [0 -3 0 10; 2 0 0 20; 0 0 -4 30];
    check('affine from the qform', max(abs(getfield(getfield(nii2jnii(f), 'NIFTIHeader'), 'Affine') - want)) < 1e-6);
    check('niiaffine on a raw header', max(abs(niiaffine(getfield(nii2jnii(f, 'nii'), 'hdr')) - want)) < 1e-6);
    rot180 = writehdr(fn('r.nii'), img, 'sform_code', 0, 'qform_code', 1, 'quatern_b', 1, 'quatern_c', 0, ...
                      'quatern_d', 0, 'pixdim', [1 1 1 1 0 0 0 0]);
    check('qform, 180 degrees about x', max(max(abs(getfield(getfield(nii2jnii(rot180), 'NIFTIHeader'), 'Affine') - ...
                                                    [1 0 0 0; 0 -1 0 0; 0 0 -1 0]))) < 1e-6);
    f = writehdr(fn('s.nii'), img, 'sform_code', 2, 'qform_code', 1, 'srow_x', [1 2 3 4], ...
                 'srow_y', [5 6 7 8], 'srow_z', [9 10 11 12]);
    check('sform wins over the qform', isequal(getfield(getfield(nii2jnii(f), 'NIFTIHeader'), 'Affine'), ...
                                               [1 2 3 4; 5 6 7 8; 9 10 11 12]));
    f = writehdr(fn('p.nii'), img, 'sform_code', 0, 'qform_code', 0, 'pixdim', [1 2 3 4 0 0 0 0]);
    check('neither: diag(pixdim)', isequal(getfield(getfield(nii2jnii(f), 'NIFTIHeader'), 'Affine'), ...
                                           [2 0 0 0; 0 3 0 0; 0 0 4 0]));
    check('signed short read as int16', isa(getfield(nii2jnii(f), 'NIFTIData'), 'int16'));
end

%%
if (ismember('scale', tests))
    banner('ApplyScale: scl_slope/scl_inter');
    img = reshape(int16(0:23), 2, 3, 4) - 5;
    f = writehdr(fn('sc.nii'), img, 'scl_slope', 0.5, 'scl_inter', -1);
    check('stored values by default', isequal(getfield(nii2jnii(f), 'NIFTIData'), img));
    sc = nii2jnii(f, 'jnii', 'ApplyScale', 1);
    check('scaled values', max(abs(double(sc.NIFTIData(:)) - (double(img(:)) * 0.5 - 1))) < 1e-6);
    check('scaled int16 is single', isa(sc.NIFTIData, 'single'));
    check('header follows: DataType', strcmp(sc.NIFTIHeader.DataType, 'single'));
    check('header follows: slope 1, intercept 0', sc.NIFTIHeader.ScaleSlope == 1 && sc.NIFTIHeader.ScaleOffset == 0);
    check('loadnifti(file, ''ApplyScale'', 1)', isequal(getfield(loadnifti(f, 'ApplyScale', 1), 'NIFTIData'), sc.NIFTIData));
    nii = nii2jnii(f, 'nii', 'ApplyScale', 1);
    check('nii format scaled', isa(nii.img, 'single') && nii.hdr.datatype == 16 && nii.hdr.scl_slope == 1);
    jnii2nii(sc, fn('sc2.nii'));
    check('scaled result written and read', isequal(getfield(nii2jnii(fn('sc2.nii')), 'NIFTIData'), sc.NIFTIData));
    f = writehdr(fn('sc3.nii'), int32(img), 'scl_slope', 2, 'scl_inter', 0);
    check('scaled int32 is double', isa(getfield(loadnifti(f, 'ApplyScale', 1), 'NIFTIData'), 'double'));
    f = writehdr(fn('sc0.nii'), img, 'scl_slope', 0, 'scl_inter', 7);
    check('slope 0: no scaling', isequal(getfield(loadnifti(f, 'ApplyScale', 1), 'NIFTIData'), img));
end

%%
fprintf('%s\n', repmat('=', 1, 79));
fprintf('%d checks, %d failed\n', JNIFTY_TEST_COUNT, JNIFTY_TEST_FAIL);
if (JNIFTY_TEST_FAIL > 0)
    error('jnifty:test', '%d of %d checks failed', JNIFTY_TEST_FAIL, JNIFTY_TEST_COUNT);
end

%% -------------------------------------------------------------------------
function banner(name)
fprintf('%s\nTest %s\n%s\n', repmat('=', 1, 79), name, repmat('=', 1, 79));

%% -------------------------------------------------------------------------
function check(name, ok)
global JNIFTY_TEST_FAIL JNIFTY_TEST_COUNT
JNIFTY_TEST_COUNT = JNIFTY_TEST_COUNT + 1;
if (isempty(ok) || ~all(ok(:)))
    JNIFTY_TEST_FAIL = JNIFTY_TEST_FAIL + 1;
    warning('Test %s: failed', name);
else
    fprintf('  %s: ok\n', name);
end

%% -------------------------------------------------------------------------
function res = raises(fhandle)
res = false;
try
    fhandle();
catch
    res = true;
end

%% -------------------------------------------------------------------------
function buf = hdrbytes(hdr, bigendian)
% the bytes of a raw header struct (the 4-byte extension flag included)
names = fieldnames(hdr);
buf = uint8([]);
for i = 1:length(names)
    val = hdr.(names{i});
    if (ischar(val))
        val = uint8(val);
    end
    if (bigendian)
        val = swapbytes(val);
    end
    buf = [buf, typecast(val(:)', 'uint8')];
end

%% -------------------------------------------------------------------------
function f = writehdr(f, img, varargin)
% savenifti with the given raw header fields changed
hdr = nifticreate(img);
for i = 1:2:length(varargin)
    hdr.(varargin{i}) = cast(varargin{i + 1}, class(hdr.(varargin{i})));
end
savenifti(img, f, hdr);

%% -------------------------------------------------------------------------
function writeraw(f, head, ext, data)
fid = fopen(f, 'wb');
fwrite(fid, [uint8(head(:)'), uint8(ext(:)'), uint8(data(:)')], 'uint8');
fclose(fid);

%% -------------------------------------------------------------------------
function b = readraw(f)
fid = fopen(f, 'rb');
b = fread(fid, inf, 'uint8=>uint8')';
fclose(fid);
