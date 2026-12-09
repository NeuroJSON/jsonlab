function affine = niiaffine(hdr)
%
%    affine = niiaffine(hdr)
%
%    The 3x4 voxel-to-world affine of a raw NIfTI-1/2 header, chosen by the
%    NIfTI rules (as nibabel and the NIfTI reference library do):
%
%      1. sform_code > 0: the srow_x/srow_y/srow_z rows
%      2. qform_code > 0: the quaternion (quatern_b/c/d), pixdim and qoffset,
%         with qfac = pixdim(1) (0 is taken as 1)
%      3. neither: diag(pixdim(2:4)) with no offset (NIfTI "method 1")
%
%    author: Qianqian Fang (q.fang <at> neu.edu)
%
%    input:
%        hdr: a raw NIfTI header, nii.hdr from nii2jnii(file, 'nii')
%
%    output:
%        affine: a 3x4 double matrix, mapping 0-based voxel indices [i;j;k;1]
%                to world coordinates
%
%    example:
%        nii = nii2jnii('test.nii', 'nii');
%        A = niiaffine(nii.hdr);
%
%    this file is part of JNIfTI specification: https://github.com/NeuroJSON/jnifty
%
%    License: Apache 2.0, see https://github.com/NeuroJSON/jnifty for details
%

pixdim = double(hdr.pixdim(:)');
zooms = pixdim(2:4);

if (isfield(hdr, 'sform_code') && double(hdr.sform_code) > 0)
    affine = double([hdr.srow_x(:)'; hdr.srow_y(:)'; hdr.srow_z(:)']);
elseif (isfield(hdr, 'qform_code') && double(hdr.qform_code) > 0)
    b = double(hdr.quatern_b);
    c = double(hdr.quatern_c);
    d = double(hdr.quatern_d);
    a2 = 1 - (b * b + c * c + d * d);
    if (a2 < 1e-7)  % b,c,d are (nearly) a unit vector: a 180-degree rotation
        nrm = sqrt(b * b + c * c + d * d);
        a = 0;
        b = b / nrm;
        c = c / nrm;
        d = d / nrm;
    else
        a = sqrt(a2);
    end
    rot = [a * a + b * b - c * c - d * d, 2 * (b * c - a * d), 2 * (b * d + a * c)
           2 * (b * c + a * d), a * a + c * c - b * b - d * d, 2 * (c * d - a * b)
           2 * (b * d - a * c), 2 * (c * d + a * b), a * a + d * d - c * c - b * b];
    if (pixdim(1) < 0)
        zooms(3) = -zooms(3);
    end
    offset = double([hdr.qoffset_x; hdr.qoffset_y; hdr.qoffset_z]);
    affine = [rot .* repmat(zooms, 3, 1), offset];
else
    affine = [diag(zooms), zeros(3, 1)];
end
