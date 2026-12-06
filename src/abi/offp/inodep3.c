#include <linux/module.h>
#include <linux/fs.h>
#include <linux/mm.h>

#define P(t, f) printk(KERN_ERR "INODEP %s.%s=%zu\n", #t, #f, offsetof(struct t, f))

static int __init inodep_init(void)
{
	printk(KERN_ERR "INODEP BEGIN\n");
	printk(KERN_ERR "INODEP sizeof(inode)=%zu\n", sizeof(struct inode));
	P(inode, i_dentry);
	P(inode, i_version);
	P(inode, i_sequence);
	P(inode, i_count);
	P(inode, i_dio_count);
	P(inode, i_writecount);
	P(inode, i_fop);
	P(inode, i_flctx);
	P(inode, i_data);
	P(inode, i_devices);
	printk(KERN_ERR "INODEP END\n");
	return -EINVAL;
}
module_init(inodep_init);
MODULE_LICENSE("GPL");
