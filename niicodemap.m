function newval = niicodemap(name, value)
%
%    newval=niicodemap(name, value)
%
%    Bi-directional conversion from NIFTI codes to human-readable JNIfTI
%    header string values
%
%    author: Qianqian Fang (q.fang <at> neu.edu)
%
%    input:
%        name: a header name as a string, currently support the below nii
%              headers: 'intent_code', 'slice_code', 'datatype', 'qform_code',
%              'sform_code' and 'xyzt_units' and their corresponding JNIfTI
%              headers:
%              'Intent','SliceType','DataType','QForm','SForm','Unit'
%        value:the current header value, if it is a code, newval will
%              output the string version; if it is a string, newval will
%              return the code
%
%    output:
%        newval: the converted header value
%
%        For the detailed nii header codes, please see
%        https://nifti.nimh.nih.gov/pub/dist/src/niftilib/nifti1.h
%
%    example:
%        newval=niicodemap('slice_code', '')
%        newval=niicodemap('datatype', 'uint64')
%        newval=niicodemap('datatype', 2)
%
%    this file was initially developed for the MCX project: https://github.com/fangq/mcx/blob/master/utils/mcxloadnii.m
%
%    this file is part of JNIfTI specification: https://github.com/NeuroJSON/jnifty
%
%    License: Apache 2.0, see https://github.com/NeuroJSON/jnifty for details
%

% code to name look-up-table
%
% Note: in Octave, `exist('containers.Map')` returns 0 even when
% containers.Map is fully functional (Octave 7+), so probe usability
% with a tiny construction instead of relying on exist().

try
    containers.Map({'k'}, {'v'});
catch
    newval = value;
    return
end

lut.intent_code = containers.Map([0, 2:24 1001:1011 2001:2005 2006:2009 2016:2018], ...
                                 {'', 'corr', 'ttest', 'ftest', 'zscore', 'chi2', 'beta', ...
                                  'binomial', 'gamma', 'poisson', 'normal', 'ncftest', ...
                                  'ncchi2', 'logistic', 'laplace', 'uniform', 'ncttest', ...
                                  'weibull', 'chi', 'invgauss', 'extval', 'pvalue', ...
                                  'logpvalue', 'log10pvalue', 'estimate', 'label', 'neuronames', ...
                                  'matrix', 'symmatrix', 'dispvec', 'vector', 'point', 'triangle', ...
                                  'quaternion', 'unitless', 'tseries', 'elem', 'rgb', 'rgba', 'shape', ...
                                  'fsl_fnirt_displacement_field', 'fsl_cubic_spline_coefficients', ...
                                  'fsl_dct_coefficients', 'fsl_quadratic_spline_coefficients', ...
                                  'fsl_topup_cubic_spline_coefficients', 'fsl_topup_quadratic_spline_coefficients', ...
                                  'fsl_topup_field'});

lut.slice_code = containers.Map(0:6, {'', 'seq+', 'seq-', 'alt+', 'alt-', 'alt2+', 'alt2-'});

lut.datatype = containers.Map([0, 2, 4, 8, 16, 32, 64, 128, 256, 512, 768, 1024, 1280, 1536, 1792, 2048, 2304], ...
                              {'', 'uint8', 'int16', 'int32', 'single', 'complex64', 'double', 'rgb24', 'int8', ...
                               'uint16', 'uint32', 'int64', 'uint64', 'double128', 'complex128', ...
                               'complex256', 'rgba32' });

lut.xyzt_units = containers.Map([0:3 8 16 24 32 40 48], ...
                                {'', 'm', 'mm', 'um', 's', 'ms', 'us', 'hz', 'ppm', 'rad'});

lut.qform_code = containers.Map(0:5, {'', 'scanner_anat', 'aligned_anat', 'talairach', 'mni_152', 'template_other'});

lut.unit = lut.xyzt_units;
lut.sform_code = lut.qform_code;
lut.slicetype = lut.slice_code;
lut.intent = lut.intent_code;

% inverse look up table

tul.intent_code = invmap(lut.intent_code);
tul.slice_code = invmap(lut.slice_code);
tul.datatype = invmap(lut.datatype);
tul.xyzt_units = invmap(lut.xyzt_units);
tul.qform_code = invmap(lut.qform_code);

tul.sform_code = tul.qform_code;
tul.slicetype = tul.slice_code;
tul.intent = tul.intent_code;
tul.unit = tul.xyzt_units;

% map from code to name, or frmo name to code

if (~isfield(lut, lower(name)))
    error('property can not be found');
end
if (~(ischar(value) || isa(value, 'string')))
    newval = lut.(lower(name))(value);
else
    if (isempty(value))
        newval = 0;  % '' (unknown/unset) is code 0 in every table
    else
        newval = tul.(lower(name))(value);
    end
end

%% -------------------------------------------------------------------------
function inv = invmap(m)
% name -> code; '' is left out: Octave 8's containers.Map cannot take an empty key
names = values(m);
codes = keys(m);
keep = ~cellfun(@isempty, names);
inv = containers.Map(names(keep), codes(keep));
